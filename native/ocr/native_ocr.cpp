// Native PP-OCRv4 pipeline. Pre/postprocessing follows PaddleOCR/RapidOCR
// (Apache-2.0); see NOTICE.md. No Python, image codecs, or video backends.
#include <windows.h>
#include <onnxruntime_cxx_api.h>
#include <opencv2/core.hpp>
#include <opencv2/imgproc.hpp>
#include <algorithm>
#include <array>
#include <cmath>
#include <cstdlib>
#include <memory>
#include <mutex>
#include <sstream>
#include <stdexcept>
#include <string>
#include <vector>

namespace {
using Quad = std::array<cv::Point2f, 4>;
std::mutex engineMutex;
std::string quote(const std::string& s) {
    std::string r = "\"";
    for (unsigned char c : s) {
        if (c == '\\' || c == '"') { r += '\\'; r += c; }
        else if (c < 32) { const char* h="0123456789abcdef"; r += "\\u00"; r+=h[c>>4]; r+=h[c&15]; }
        else r += c;
    }
    return r + '"';
}
int utf16Length(const std::string& s) {
    int n=0;
    for (unsigned char c:s) if ((c&0xc0)!=0x80) n+=(c>=0xf0 ? 2:1);
    return n;
}
void checkCancelled(volatile LONG* flag) {
    if (flag && InterlockedCompareExchange(flag,0,0)) throw std::runtime_error("OCR cancelled");
}
Quad ordered(const cv::RotatedRect& rect) {
    Quad q;rect.points(q.data());
    std::sort(q.begin(),q.end(),[](auto a,auto b){return a.x<b.x;});
    if(q[0].y>q[1].y)std::swap(q[0],q[1]);
    if(q[2].y>q[3].y)std::swap(q[2],q[3]);
    return {q[0],q[2],q[3],q[1]};
}
void writeQuad(std::ostream& out,const Quad& q) {
    out<<'[';for(int i=0;i<4;++i){if(i)out<<',';out<<'['<<std::lround(q[i].x)<<','<<std::lround(q[i].y)<<']';}out<<']';
}
struct Model {
    Ort::Session session{nullptr};
    std::string input,output;
    Model(Ort::Env& env,Ort::SessionOptions& opts,const std::wstring& file):session(env,file.c_str(),opts) {
        Ort::AllocatorWithDefaultOptions a;
        input=session.GetInputNameAllocated(0,a).get();output=session.GetOutputNameAllocated(0,a).get();
    }
    Ort::Value run(cv::Mat bgr,int width,int height,bool pad) {
        const int scaled=pad ? std::min(width,static_cast<int>(std::ceil(height*bgr.cols/double(bgr.rows)))):width;
        cv::Mat resized;cv::resize(bgr,resized,{scaled,height});
        std::vector<float> data(static_cast<size_t>(3)*width*height,0.0f);
        for(int y=0;y<height;++y)for(int x=0;x<scaled;++x)for(int c=0;c<3;++c)
            data[(static_cast<size_t>(c)*height+y)*width+x]=resized.at<cv::Vec3b>(y,x)[c]/127.5f-1.0f;
        std::array<int64_t,4> dims{1,3,height,width};
        auto mem=Ort::MemoryInfo::CreateCpu(OrtArenaAllocator,OrtMemTypeDefault);
        auto value=Ort::Value::CreateTensor<float>(mem,data.data(),data.size(),dims.data(),4);
        const char* in=input.c_str();const char* out=output.c_str();
        auto values=session.Run(Ort::RunOptions{nullptr},&in,&value,1,&out,1);
        return std::move(values[0]);
    }
};
struct Character {std::string text;int step,start;float score;};
struct Line {std::string text;Quad box;std::vector<Character> characters;int steps,cropWidth,cropHeight,recWidth;bool tall,upsideDown;float score;};
struct Engine {
    // Runtime stays loaded until after all Ort objects have been destroyed.
    struct Library {HMODULE handle=nullptr;~Library(){if(handle)FreeLibrary(handle);}} library;
    std::unique_ptr<Ort::Env> env;
    Ort::SessionOptions options{nullptr};
    std::unique_ptr<Model> det,cls,rec;
    std::vector<std::string> alphabet;
    std::wstring modelDir;
    explicit Engine(const std::wstring& dir):modelDir(dir) {
        wchar_t path[32768];HMODULE self=nullptr;
        GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS|GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
                          reinterpret_cast<LPCWSTR>(&engineMutex),&self);
        DWORD len=GetModuleFileNameW(self,path,32768);if(!len||len>=32768)throw std::runtime_error("OCR DLL path unavailable");
        std::wstring own(path,len);own=own.substr(0,own.find_last_of(L"\\/")+1)+L"onnxruntime.dll";
        library.handle=LoadLibraryExW(own.c_str(),nullptr,LOAD_LIBRARY_SEARCH_DLL_LOAD_DIR|LOAD_LIBRARY_SEARCH_DEFAULT_DIRS);
        if(!library.handle)throw std::runtime_error("Cannot load native ONNX Runtime (error "+std::to_string(GetLastError())+")");
        auto getBase=reinterpret_cast<const OrtApiBase*(ORT_API_CALL*)()>(GetProcAddress(library.handle,"OrtGetApiBase"));
        if(!getBase)throw std::runtime_error("Invalid ONNX Runtime DLL");
        auto api=getBase()->GetApi(ORT_API_VERSION);if(!api)throw std::runtime_error("Incompatible ONNX Runtime API");
        Ort::InitApi(api);env=std::make_unique<Ort::Env>(ORT_LOGGING_LEVEL_ERROR,"YOUTMD-OCR");
        options=Ort::SessionOptions();options.SetIntraOpNumThreads(std::max(1,std::min(4,int(cv::getNumberOfCPUs()))));
        options.SetInterOpNumThreads(1);options.SetGraphOptimizationLevel(ORT_ENABLE_ALL);
        options.AddConfigEntry("session.intra_op.allow_spinning","0");
        cv::setNumThreads(1);
        det=std::make_unique<Model>(*env,options,dir+L"/ch_PP-OCRv4_det_infer.onnx");
        cls=std::make_unique<Model>(*env,options,dir+L"/ch_ppocr_mobile_v2.0_cls_infer.onnx");
        rec=std::make_unique<Model>(*env,options,dir+L"/ch_PP-OCRv4_rec_infer.onnx");
        Ort::AllocatorWithDefaultOptions a;
        auto chars=rec->session.GetModelMetadata().LookupCustomMetadataMapAllocated("character",a);
        if(!chars)throw std::runtime_error("Recognition model has no character dictionary");
        alphabet.emplace_back("");std::istringstream lines(chars.get());std::string line;
        while(std::getline(lines,line)){if(!line.empty()&&line.back()=='\r')line.pop_back();alphabet.push_back(line);}
        alphabet.emplace_back(" ");
    }
    std::vector<Quad> detect(const cv::Mat& image,volatile LONG* cancel) {
        double ratio=std::max(1.0,736.0/std::min(image.rows,image.cols));
        int w=std::max(32,int(std::nearbyint(image.cols*ratio/32))*32);
        int h=std::max(32,int(std::nearbyint(image.rows*ratio/32))*32);
        checkCancelled(cancel);auto output=det->run(image,w,h,false);checkCancelled(cancel);
        auto dims=output.GetTensorTypeAndShapeInfo().GetShape();
        h=int(dims[dims.size()-2]);w=int(dims.back());
        cv::Mat pred(h,w,CV_32F,output.GetTensorMutableData<float>()),mask;
        cv::compare(pred,0.3,mask,cv::CMP_GT);cv::dilate(mask,mask,cv::Mat::ones(2,2,CV_8U));
        std::vector<std::vector<cv::Point>> contours;cv::findContours(mask,contours,cv::RETR_LIST,cv::CHAIN_APPROX_SIMPLE);
        std::vector<Quad> result;
        for(size_t i=0;i<std::min<size_t>(1000,contours.size());++i) {
            if(contours[i].size()<3)continue;
            auto rect=cv::minAreaRect(contours[i]);if(std::min(rect.size.width,rect.size.height)<3)continue;
            Quad points=ordered(rect);cv::Rect bounds=cv::boundingRect(std::vector<cv::Point2f>(points.begin(),points.end()));
            bounds &= cv::Rect(0,0,w,h);if(bounds.empty())continue;
            cv::Mat scoreMask=cv::Mat::zeros(bounds.size(),CV_8U);std::vector<cv::Point> polygon;
            for(auto p:points)polygon.emplace_back(int(p.x)-bounds.x,int(p.y)-bounds.y);
            cv::fillConvexPoly(scoreMask,polygon,1);
            if(cv::mean(pred(bounds),scoreMask)[0]<0.5)continue;
            // DB unclip expands the detected minimum rectangle by area*ratio/perimeter.
            // Its enclosing rectangle is identical to a round polygon offset's.
            float d=rect.size.area()*1.6f/(2*(rect.size.width+rect.size.height));
            rect.size.width+=2*d;rect.size.height+=2*d;points=ordered(rect);
            if(std::min(rect.size.width,rect.size.height)<5)continue;
            for(auto& p:points){p.x=std::clamp(float(std::nearbyint(p.x/w*image.cols)),0.0f,float(image.cols-1));p.y=std::clamp(float(std::nearbyint(p.y/h*image.rows)),0.0f,float(image.rows-1));}
            if(cv::norm(points[0]-points[1])>3&&cv::norm(points[0]-points[3])>3)result.push_back(points);
        }
        std::sort(result.begin(),result.end(),[](const Quad& a,const Quad& b){return a[0].y==b[0].y?a[0].x<b[0].x:a[0].y<b[0].y;});
        for(size_t i=1;i<result.size();++i)for(size_t j=i;j>0;--j)
            if(std::abs(result[j][0].y-result[j-1][0].y)<10&&result[j][0].x<result[j-1][0].x)std::swap(result[j],result[j-1]);else break;
        return result;
    }
    Line recognize(const cv::Mat& image,const Quad& box,volatile LONG* cancel) {
        Line line{};line.box=box;
        int w=std::max(1,int(std::max(cv::norm(box[0]-box[1]),cv::norm(box[2]-box[3]))));
        int h=std::max(1,int(std::max(cv::norm(box[0]-box[3]),cv::norm(box[1]-box[2]))));
        Quad target{cv::Point2f(0,0),cv::Point2f(float(w),0),cv::Point2f(float(w),float(h)),cv::Point2f(0,float(h))};
        cv::Mat crop;cv::warpPerspective(image,crop,cv::getPerspectiveTransform(box.data(),target.data()),{w,h},cv::INTER_CUBIC,cv::BORDER_REPLICATE);
        line.tall=h/double(w)>=1.5;if(line.tall)cv::rotate(crop,crop,cv::ROTATE_90_COUNTERCLOCKWISE);
        checkCancelled(cancel);auto classification=cls->run(crop,192,48,true);checkCancelled(cancel);
        const float* angles=classification.GetTensorData<float>();line.upsideDown=angles[1]>angles[0]&&angles[1]>0.9f;
        if(line.upsideDown)cv::rotate(crop,crop,cv::ROTATE_180);
        line.cropWidth=crop.cols;line.cropHeight=crop.rows;
        line.recWidth=std::max(320,int(std::ceil(48.0*crop.cols/crop.rows)));
        auto prediction=rec->run(crop,line.recWidth,48,true);checkCancelled(cancel);
        auto dims=prediction.GetTensorTypeAndShapeInfo().GetShape();
        if(dims.size()!=3||size_t(dims[2])!=alphabet.size())throw std::runtime_error("Recognition dictionary/output mismatch");
        line.steps=int(dims[1]);const float* prob=prediction.GetTensorData<float>();int last=-1,start=0;
        for(int t=0;t<line.steps;++t) {
            const float* row=prob+size_t(t)*alphabet.size();int k=int(std::max_element(row,row+alphabet.size())-row);
            if(k!=0&&k!=last){line.characters.push_back({alphabet[k],t,start,row[k]});line.text+=alphabet[k];start+=utf16Length(alphabet[k]);line.score+=row[k];}
            last=k;
        }
        if(!line.characters.empty())line.score/=float(line.characters.size());return line;
    }
    std::string run(const cv::Mat& source,volatile LONG* cancel) {
        cv::Mat image=source;double ratio=std::min(1.0,2000.0/std::max(source.cols,source.rows));
        if(ratio<1)cv::resize(source,image,{},ratio,ratio);
        if(std::min(image.cols,image.rows)<30) {ratio*=30.0/std::min(image.cols,image.rows);cv::resize(source,image,{},ratio,ratio);}
        const double sx=source.cols/double(image.cols),sy=source.rows/double(image.rows);
        int padding=0;if(image.rows<=30||image.cols/double(image.rows)>8){padding=std::abs(std::max(image.cols/8,30)*2-image.rows)/2;cv::copyMakeBorder(image,image,padding,padding,0,0,cv::BORDER_CONSTANT,cv::Scalar(0,0,0));}
        auto boxes=detect(image,cancel);std::vector<Line> lines;
        for(auto box:boxes){checkCancelled(cancel);auto line=recognize(image,box,cancel);if(!line.text.empty()&&line.score>=0.5f)lines.push_back(std::move(line));}
        std::ostringstream out;out.imbue(std::locale::classic());out<<"{\"ok\":true,\"engine\":\"PP-OCRv4 / native ONNX Runtime\",\"imageSize\":["<<source.cols<<','<<source.rows<<"],\"text\":";
        std::string text;for(auto& l:lines){if(!text.empty())text+='\n';text+=l.text;}out<<quote(text)<<",\"blocks\":[";
        bool first=true;
        auto mapped=[&](Quad q){for(auto& p:q){p.x=std::clamp(float(p.x*sx),0.0f,float(source.cols));p.y=std::clamp(float((p.y-padding)*sy),0.0f,float(source.rows));}return q;};
        for(auto& l:lines) {
            if(!first)out<<',';first=false;out<<"{\"text\":"<<quote(l.text)<<",\"score\":"<<l.score<<",\"box\":";writeQuad(out,mapped(l.box));out<<",\"characters\":[";
            // CTC peak positions locate individual characters, including gaps and
            // repeated glyphs. Transform the cells back through orientation/crop.
            for(size_t c=0;c<l.characters.size();++c){
                if(c)out<<',';auto& ch=l.characters[c];double factor=l.recWidth/48.0*l.cropHeight/l.cropWidth;
                double center=(ch.step+0.5)/l.steps*factor;
                double prev=c ? (l.characters[c-1].step+0.5)/l.steps*factor : center-2*std::min(0.5*l.cropHeight/l.cropWidth,center);
                double next=c+1<l.characters.size() ? (l.characters[c+1].step+0.5)/l.steps*factor : center+2*std::min(0.5*l.cropHeight/l.cropWidth,1-center);
                double left=std::clamp((prev+center)/2,0.0,1.0),right=std::clamp((center+next)/2,0.0,1.0);
                Quad cell;
                std::array<cv::Point2f,4> uv{cv::Point2f(float(left),0),cv::Point2f(float(right),0),cv::Point2f(float(right),1),cv::Point2f(float(left),1)};
                for(int k=0;k<4;++k){double u=uv[k].x,v=uv[k].y;if(l.upsideDown){u=1-u;v=1-v;}if(l.tall){double a=u;u=1-v;v=a;}
                    cell[k]=l.box[0]*float((1-u)*(1-v))+l.box[1]*float(u*(1-v))+l.box[2]*float(u*v)+l.box[3]*float((1-u)*v);}
                out<<"{\"text\":"<<quote(ch.text)<<",\"start\":"<<ch.start<<",\"box\":";writeQuad(out,mapped(cell));out<<'}';
            }out<<"]}";
        }out<<"]}";return out.str();
    }
};
// Explicit lifetime: destroying Ort sessions during DLL_PROCESS_DETACH would
// join worker threads while Windows holds the loader lock. The host calls
// Shutdown outside DllMain, after the last recognition job has joined.
Engine* engine=nullptr;
}
extern "C" __declspec(dllexport) int __cdecl YoutmdOCRVersion(){return 1;}
extern "C" __declspec(dllexport) void __cdecl YoutmdOCRFree(char* value){std::free(value);}
extern "C" __declspec(dllexport) void __cdecl YoutmdOCRShutdown(){std::lock_guard<std::mutex> lock(engineMutex);delete engine;engine=nullptr;}
extern "C" __declspec(dllexport) int __cdecl YoutmdOCRRecognize(const unsigned char* bgra,int width,int height,int stride,const wchar_t* models,volatile LONG* cancel,char** result){
    if(!result)return -1;*result=nullptr;std::string json;int status=0;
    try{
        if(!bgra||!models||width<1||height<1||width>16384||height>16384||stride<width*4||size_t(width)*height>100000000)throw std::runtime_error("Invalid OCR bitmap");
        std::lock_guard<std::mutex> lock(engineMutex);checkCancelled(cancel);
        if(!engine||engine->modelDir!=models){auto next=std::make_unique<Engine>(models);delete engine;engine=next.release();}
        cv::Mat image;cv::cvtColor(cv::Mat(height,width,CV_8UC4,const_cast<unsigned char*>(bgra),stride),image,cv::COLOR_BGRA2BGR);
        json=engine->run(image,cancel);
    }catch(const std::exception& e){status=1;json="{\"ok\":false,\"error\":"+quote(e.what())+"}";}
    catch(...){status=1;json="{\"ok\":false,\"error\":\"Unexpected native OCR failure\"}";}
    *result=static_cast<char*>(std::malloc(json.size()+1));if(!*result)return -2;
    std::copy(json.begin(),json.end(),*result);(*result)[json.size()]=0;return status;
}
