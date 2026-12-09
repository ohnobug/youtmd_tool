param([string]$OutputDirectory=$PSScriptRoot,[string]$DiagnosticsDirectory='')
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

# Build actual target-size frames rather than asking GetHicon/Icon.Save to
# quantize one 64px bitmap into a palette icon. No unmanaged HICON is created.
$source = @'
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.IO;
using System.Runtime.InteropServices;

public static class YoutmdIconBuilder {
    sealed class Frame { public int Size; public byte[] Premultiplied; public byte[] Straight; public byte[] PNG; }

    static Frame Render(int size) {
        const int samples = 8;
        int side = size * samples;
        byte[] high = new byte[side * side * 4];
        using (Bitmap bitmap = new Bitmap(side, side, PixelFormat.Format32bppPArgb)) {
            using (Graphics graphics = Graphics.FromImage(bitmap)) {
                graphics.Clear(Color.Transparent);
                graphics.SmoothingMode = SmoothingMode.AntiAlias;
                graphics.PixelOffsetMode = PixelOffsetMode.HighQuality;
                graphics.CompositingQuality = CompositingQuality.HighQuality;
                graphics.ScaleTransform(samples, samples);
                float margin = Math.Max(.375f, size / 64f);
                RectangleF tile = new RectangleF(margin,margin,size-2*margin,size-2*margin);
                float radius = size*14/64f, arc=radius*2;
                using (GraphicsPath outline = new GraphicsPath()) {
                    outline.AddArc(tile.Left,tile.Top,arc,arc,180,90);
                    outline.AddArc(tile.Right-arc,tile.Top,arc,arc,270,90);
                    outline.AddArc(tile.Right-arc,tile.Bottom-arc,arc,arc,0,90);
                    outline.AddArc(tile.Left,tile.Bottom-arc,arc,arc,90,90);outline.CloseFigure();
                    using (LinearGradientBrush face = new LinearGradientBrush(tile,Color.FromArgb(59,130,246),Color.FromArgb(98,88,232),45f))
                        graphics.FillPath(face,outline);
                }
                using (Pen letter = new Pen(Color.White,size*7/64f)) {
                    letter.StartCap=LineCap.Round;letter.EndCap=LineCap.Round;letter.LineJoin=LineJoin.Round;
                    graphics.DrawLines(letter,new PointF[]{new PointF(size*18/64f,size*19/64f),new PointF(size*32/64f,size*34/64f),new PointF(size*46/64f,size*19/64f)});
                    graphics.DrawLine(letter,size*32/64f,size*34/64f,size*32/64f,size*47/64f);
                }
            }
            BitmapData data = bitmap.LockBits(new Rectangle(0,0,side,side),ImageLockMode.ReadOnly,PixelFormat.Format32bppPArgb);
            try { for(int y=0;y<side;y++) Marshal.Copy(IntPtr.Add(data.Scan0,y*data.Stride),high,y*side*4,side*4); }
            finally { bitmap.UnlockBits(data); }
        }
        Frame frame = new Frame { Size=size, Premultiplied=new byte[size*size*4], Straight=new byte[size*size*4] };
        int count = samples*samples;
        for(int y=0;y<size;y++) for(int x=0;x<size;x++) {
            int target=(y*size+x)*4;
            for(int c=0;c<4;c++) {
                int sum=0;
                for(int sy=0;sy<samples;sy++) for(int sx=0;sx<samples;sx++)
                    sum+=high[((y*samples+sy)*side+x*samples+sx)*4+c];
                frame.Premultiplied[target+c]=(byte)((sum+count/2)/count);
            }
            int alpha=frame.Premultiplied[target+3];
            frame.Straight[target+3]=(byte)alpha;
            for(int c=0;c<3;c++) {
                int value=frame.Premultiplied[target+c];
                if(value>alpha) throw new InvalidDataException("Invalid premultiplied source pixel.");
                frame.Straight[target+c]=alpha==0?(byte)0:(byte)Math.Min(255,(value*255+alpha/2)/alpha);
            }
        }
        using(Bitmap bitmap = new Bitmap(size,size,PixelFormat.Format32bppArgb)) {
            BitmapData data=bitmap.LockBits(new Rectangle(0,0,size,size),ImageLockMode.WriteOnly,PixelFormat.Format32bppArgb);
            try { for(int y=0;y<size;y++) Marshal.Copy(frame.Straight,y*size*4,IntPtr.Add(data.Scan0,y*data.Stride),size*4); }
            finally { bitmap.UnlockBits(data); }
            using(MemoryStream stream=new MemoryStream()) { bitmap.Save(stream,ImageFormat.Png);frame.PNG=stream.ToArray(); }
        }
        return frame;
    }

    static byte[] DIB(Frame frame,bool premultiplied) {
        int size=frame.Size, maskStride=((size+31)/32)*4;
        byte[] pixels=premultiplied?frame.Premultiplied:frame.Straight;
        using(MemoryStream stream=new MemoryStream()) using(BinaryWriter writer=new BinaryWriter(stream)) {
            writer.Write((uint)40);writer.Write(size);writer.Write(size*2);
            writer.Write((ushort)1);writer.Write((ushort)32);writer.Write((uint)0);
            writer.Write((uint)(size*size*4+maskStride*size));
            writer.Write(0);writer.Write(0);writer.Write((uint)0);writer.Write((uint)0);
            for(int y=size-1;y>=0;y--) writer.Write(pixels,y*size*4,size*4);
            for(int y=size-1;y>=0;y--) {
                byte[] mask=new byte[maskStride];
                for(int x=0;x<size;x++) if(frame.Premultiplied[(y*size+x)*4+3]==0) mask[x/8]|=(byte)(0x80>>(x%8));
                writer.Write(mask);
            }
            return stream.ToArray();
        }
    }

    static void SaveICO(string filename,List<Frame> frames,bool premultiplied) {
        List<byte[]> images=new List<byte[]>();
        foreach(Frame frame in frames) images.Add(frame.Size==256?frame.PNG:DIB(frame,premultiplied));
        using(FileStream stream=File.Create(filename)) using(BinaryWriter writer=new BinaryWriter(stream)) {
            writer.Write((ushort)0);writer.Write((ushort)1);writer.Write((ushort)frames.Count);
            int offset=6+16*frames.Count;
            for(int i=0;i<frames.Count;i++) {
                writer.Write((byte)(frames[i].Size==256?0:frames[i].Size));writer.Write((byte)(frames[i].Size==256?0:frames[i].Size));
                writer.Write((byte)0);writer.Write((byte)0);writer.Write((ushort)1);writer.Write((ushort)32);
                writer.Write((uint)images[i].Length);writer.Write((uint)offset);offset+=images[i].Length;
            }
            foreach(byte[] image in images) writer.Write(image);
        }
    }

    public static void Generate(string directory,string diagnostics) {
        Directory.CreateDirectory(directory);
        List<Frame> frames=new List<Frame>();
        foreach(int size in new int[]{16,20,24,32,40,48,64,128,256}) frames.Add(Render(size));
        // ICO DIB pixels are unassociated BGRA. Windows performs its own
        // premultiplication when loading HICON; filtering still used PArgb.
        SaveICO(Path.Combine(directory,"youtmd.ico"),frames,false);
        SaveICO(Path.Combine(directory,"clock.ico"),frames,false); // Legacy internal path.
        File.WriteAllBytes(Path.Combine(directory,"youtmd.png"),frames[frames.Count-1].PNG);
        File.WriteAllBytes(Path.Combine(directory,"clock.png"),frames[frames.Count-1].PNG);
        if(!String.IsNullOrEmpty(diagnostics)) {
            Directory.CreateDirectory(diagnostics);
            foreach(Frame frame in frames) File.WriteAllBytes(Path.Combine(diagnostics,"clock-"+frame.Size+".png"),frame.PNG);
            SaveICO(Path.Combine(diagnostics,"clock-premult-debug.ico"),frames,true);
        }
    }
}
'@
if (-not ('YoutmdIconBuilder' -as [type])) {
    $references = @([System.Drawing.Bitmap].Assembly.Location,[System.Drawing.Color].Assembly.Location) | Select-Object -Unique
    $collections = Join-Path $PSHOME 'ref\System.Collections.dll'
    if (Test-Path -LiteralPath $collections) { $references += $collections }
    # Current PowerShell's System.Drawing splits the GDI interfaces into
    # private Windows assemblies; Windows PowerShell 5 keeps them together.
    $drawingDirectory = Split-Path -Parent ([System.Drawing.Bitmap].Assembly.Location)
    $references += @(Get-ChildItem -LiteralPath $drawingDirectory -Filter 'System.Private.Windows.*.dll' | Select-Object -ExpandProperty FullName)
    Add-Type -TypeDefinition $source -ReferencedAssemblies $references
}
[YoutmdIconBuilder]::Generate([IO.Path]::GetFullPath($OutputDirectory),$(if($DiagnosticsDirectory){[IO.Path]::GetFullPath($DiagnosticsDirectory)}else{''}))
Write-Output 'Generated Youtmd transparent 32-bit Y mark: 16,20,24,32,40,48,64,128,256.'
