unit ShareQRDialog;
{$mode objfpc}{$H+}{$codepage utf8}
interface
uses AppLanguage, Classes,SysUtils,Forms,Controls,Graphics,ExtCtrls,StdCtrls,ShareQREncoder;
type
 TShareQRForm=class(TForm)
 private
  FCode:TShareQR;FImage:TPaintBox;FURL:TEdit;FHint:TLabel;
  procedure PaintCode(Sender:TObject);
  procedure CopyURL(Sender:TObject);
 public
  constructor CreateForAddress(AOwner:TComponent;const URL:string);
 end;
procedure ShowShareQRCode(Owner:TComponent;const URL:string);
implementation
uses Math,Types,NativeClipboardText,CopyFeedback,NativeErrors,V16Style,I18nUI;
constructor TShareQRForm.CreateForAddress(AOwner:TComponent;const URL:string);
var Button:TV16Button;
begin
 inherited CreateNew(AOwner);Name:='ShareQRCodeDialog';Caption:=Tr('扫码打开')+' · '+ProductName;BorderStyle:=bsDialog;ShowInTaskbar:=stNever;
 Position:=poScreenCenter;PopupMode:=pmExplicit;if AOwner is TCustomForm then begin PopupParent:=TCustomForm(AOwner);Position:=poOwnerFormCenter;end;
 ClientWidth:=400;ClientHeight:=430;Color:=V16Background;Font.Name:='Microsoft YaHei UI';Font.Height:=-13;
 FHint:=TLabel.Create(Self);FHint.Parent:=Self;FHint.Caption:=Tr('手机连接同一内网，扫码打开共享页面');FHint.SetBounds(16,14,368,24);
 FImage:=TPaintBox.Create(Self);FImage.Parent:=Self;FImage.Name:='ShareQRCodeImage';FImage.SetBounds(50,45,300,300);FImage.OnPaint:=@PaintCode;
 FURL:=V16Edit(Self,Self,URL,16,350,368);FURL.Name:='ShareQRCodeURL';FURL.ReadOnly:=True;
 Button:=TV16Button.Create(Self);Button.Parent:=Self;Button.Caption:=Tr('复制地址');Button.SetBounds(216,386,88,28);Button.OnClick:=@CopyURL;
 Button:=TV16Button.Create(Self);Button.Parent:=Self;Button.Caption:=Tr('关闭');Button.SetBounds(312,386,72,28);Button.ModalResult:=mrClose;Button.Cancel:=True;
 FCode:=EncodeShareQRCode(URL);
 AutoAdjustLayout(lapAutoAdjustForDPI,96,Screen.PixelsPerInch,1,1);
 LocalizeUI(Self);
end;
procedure TShareQRForm.PaintCode(Sender:TObject);
var X,Y,Step,CodeLeft,CodeTop:Integer;C:TCanvas;
begin
 C:=FImage.Canvas;C.Brush.Color:=clWhite;C.FillRect(FImage.ClientRect);if FCode.Size=0 then Exit;
 Step:=Max(1,Min(FImage.Width,FImage.Height)div(FCode.Size+8));CodeLeft:=(FImage.Width-(FCode.Size+8)*Step)div 2+4*Step;CodeTop:=(FImage.Height-(FCode.Size+8)*Step)div 2+4*Step;
 C.Brush.Color:=clBlack;for Y:=0 to FCode.Size-1 do for X:=0 to FCode.Size-1 do if FCode.Modules[Y*FCode.Size+X]<>0 then
  C.FillRect(Types.Rect(CodeLeft+X*Step,CodeTop+Y*Step,CodeLeft+(X+1)*Step,CodeTop+(Y+1)*Step));
end;
procedure TShareQRForm.CopyURL(Sender:TObject);
begin
 try WriteClipboardText(Handle,FURL.Text);ShowCopyFeedback(Self,True);
 except on E:Exception do ShowCopyFeedback(Self,False,NativeExceptionMessage(E));end;
end;
procedure ShowShareQRCode(Owner:TComponent;const URL:string);
var F:TShareQRForm;
begin F:=TShareQRForm.CreateForAddress(Owner,URL);try F.ShowModal;finally F.Free;end;end;
end.
