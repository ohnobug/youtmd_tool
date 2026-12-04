program SettingsWheelTests;
{$mode objfpc}{$H+}{$codepage utf8}
{$R ../app.res}
uses Interfaces,Forms,Classes,SysUtils,Types,Windows,Controls,StdCtrls,ExtCtrls,Spin,CommCtrl,
  V16Style,V16ScrollBox,TestWindowIsolation,ToolsConfig;
type TEvents=class
  Changes:Integer;procedure Changed(Sender:TObject);
end;
var F:TForm;Scroll:TV16ScrollBox;Combo,Peer:TV16Combo;Events:TEvents;SpinEdit:TSpinEdit;Slider:TV16Slider;
  Tail:TPanel;Info:Windows.TComboBoxInfo;Checks,Top,Selected,Changes,Row:Integer;Arrow:HWND;
  OriginalListProc:WNDPROC;R,Overlap:Windows.TRect;I:Integer;
procedure TEvents.Changed(Sender:TObject);
begin Inc(Changes);Peer.ItemIndex:=Combo.ItemIndex;end;
function IsolatedListProc(Wnd:HWND;Msg:UINT;WP:WPARAM;LP:LPARAM):LRESULT;stdcall;
var Pos:PWindowPos;
begin
 Result:=CallWindowProcW(OriginalListProc,Wnd,Msg,WP,LP);
 if Msg=WM_WINDOWPOSCHANGING then begin Pos:=PWindowPos(LP);Pos^.x:=20000;Pos^.y:=20400;Pos^.flags:=(Pos^.flags and not SWP_NOMOVE)or SWP_NOACTIVATE;end;
end;
procedure Check(OK:Boolean;const S:string);
begin Inc(Checks);if not OK then raise Exception.Create(S);WriteLn('PASS ',S);end;
procedure WheelDelta(Handle:HWND;Delta:SmallInt);
begin SendMessageW(Handle,WM_MOUSEWHEEL,WPARAM(Word(Delta))shl 16,0);end;
procedure Wheel(Handle:HWND);
begin WheelDelta(Handle,-120);end;
begin
  Application.Initialize;HideTestApplicationWindow;F:=TForm.CreateNew(nil);Events:=TEvents.Create;
  try
    try
      F.Position:=poDesigned;F.ShowInTaskbar:=stNever;F.SetBounds(20000,20000,420,300);
      Scroll:=TV16ScrollBox.Create(F);Scroll.Parent:=F;Scroll.Align:=alClient;Scroll.BorderStyle:=bsNone;
      Combo:=TV16Combo.Create(F);Combo.Parent:=Scroll;Combo.SetBounds(10,10,200,30);GlobalHotkeyChoices(Combo.Items);Combo.DropDownCount:=8;Combo.ItemIndex:=1;
      Peer:=TV16Combo.Create(F);Peer.Parent:=Scroll;Peer.SetBounds(240,10,120,30);Peer.Items.Assign(Combo.Items);Peer.ItemIndex:=1;Combo.OnChange:=@Events.Changed;
      SpinEdit:=V16Spin(F,Scroll,50,0,100,10,60,200);
      Slider:=TV16Slider.Create(F);Slider.Parent:=Scroll;Slider.SetBounds(10,110,200,30);Slider.Position:=50;
      Tail:=TPanel.Create(F);Tail.Parent:=Scroll;Tail.SetBounds(0,600,100,30);
      F.HandleNeeded;SetWindowLongPtrW(F.Handle,GWL_EXSTYLE,(GetWindowLongPtrW(F.Handle,GWL_EXSTYLE)and not WS_EX_APPWINDOW)or WS_EX_NOACTIVATE or WS_EX_TOOLWINDOW);
      F.Visible:=True;ShowWindow(F.Handle,SW_SHOWNOACTIVATE);Application.ProcessMessages;Scroll.RefreshScrollMetrics;
      Wheel(Combo.Handle);Check(Combo.ItemIndex=1,'wheel over a closed dropdown preserves its selection');Check(Scroll.VertScrollBar.Position>0,'dropdown wheel scrolls its surrounding page');
      FillChar(Info,SizeOf(Info),0);Info.cbSize:=SizeOf(Info);Check(Windows.GetComboBoxInfo(Combo.Handle,@Info),'native dropdown list exists');
      Wheel(Info.hwndList);Check(Combo.ItemIndex=1,'wheel sent to the popup list cannot change selection');
      OriginalListProc:=WNDPROC(SetWindowLongPtrW(Info.hwndList,GWLP_WNDPROC,PtrInt(@IsolatedListProc)));
      try
        SetWindowLongPtrW(Info.hwndList,GWL_EXSTYLE,(GetWindowLongPtrW(Info.hwndList,GWL_EXSTYLE)and not WS_EX_APPWINDOW)or WS_EX_TOOLWINDOW or WS_EX_NOACTIVATE);
        Scroll.VertScrollBar.Position:=0;Combo.DroppedDown:=True;
        Check(Combo.DroppedDown and IsWindowVisible(Info.hwndList),'real native popup opens for the global hotkey choices');
        Windows.GetWindowRect(Info.hwndList,R);
        for I:=0 to Screen.MonitorCount-1 do Check(not Windows.IntersectRect(Overlap,R,Screen.Monitors[I].BoundsRect),'test popup remains outside visible monitor '+IntToStr(I));
        Selected:=Combo.ItemIndex;Changes:=Events.Changes;SendMessageW(Combo.Handle,CB_SETTOPINDEX,0,0);
        Wheel(Info.hwndList);Top:=SendMessageW(Combo.Handle,CB_GETTOPINDEX,0,0);
        Check(Top>0,'wheel over the expanded native list scrolls its actual top item');
        Check((Combo.ItemIndex=Selected)and(Events.Changes=Changes)and(Peer.ItemIndex=Selected),'popup scrolling never commits an option or sends a false change event');
        Check(Scroll.VertScrollBar.Position=0,'expanded list wheel stays in the popup instead of moving the settings page');
        Wheel(Combo.Handle);Check(SendMessageW(Combo.Handle,CB_GETTOPINDEX,0,0)>Top,'wheel routed to the expanded combo scrolls the same list');
        Top:=SendMessageW(Combo.Handle,CB_GETTOPINDEX,0,0);WheelDelta(Info.hwndList,120);
        Check(SendMessageW(Combo.Handle,CB_GETTOPINDEX,0,0)<Top,'reverse wheel scrolls the expanded list upward');
        SendMessageW(Combo.Handle,CB_SETTOPINDEX,0,0);WheelDelta(Info.hwndList,-60);
        Check(SendMessageW(Combo.Handle,CB_GETTOPINDEX,0,0)=0,'a partial high-resolution wheel delta waits without changing selection');
        WheelDelta(Info.hwndList,-60);Check(SendMessageW(Combo.Handle,CB_GETTOPINDEX,0,0)>0,'two partial wheel deltas accumulate to one popup scroll step');
        Top:=SendMessageW(Combo.Handle,CB_GETTOPINDEX,0,0);SendMessageW(Info.hwndList,WM_VSCROLL,SB_LINEDOWN,0);
        Check(SendMessageW(Combo.Handle,CB_GETTOPINDEX,0,0)>Top,'the native popup scrollbar still moves the viewport');
        Selected:=Combo.ItemIndex;SendMessageW(Combo.Handle,WM_KEYDOWN,VK_DOWN,0);SendMessageW(Combo.Handle,WM_KEYUP,VK_DOWN,0);
        Check((Combo.ItemIndex=Selected+1)and(Peer.ItemIndex=Combo.ItemIndex)and(Events.Changes>Changes),'deliberate keyboard selection still notifies and synchronizes its peer');
        SendMessageW(Combo.Handle,WM_KEYDOWN,VK_RETURN,0);SendMessageW(Combo.Handle,WM_KEYUP,VK_RETURN,0);
        Check(not Combo.DroppedDown,'Enter closes the native popup normally');
        Combo.DroppedDown:=True;Wheel(Info.hwndList);Row:=SendMessageW(Combo.Handle,CB_GETTOPINDEX,0,0)+1;
        Check(SendMessageW(Info.hwndList,LB_GETITEMRECT,Row,LPARAM(@R))<>LB_ERR,'the scrolled popup exposes an actual clickable item rectangle');
        Changes:=Events.Changes;SendMessageW(Info.hwndList,WM_LBUTTONDOWN,MK_LBUTTON,MAKELPARAM(R.Left+8,(R.Top+R.Bottom)div 2));
        SendMessageW(Info.hwndList,WM_LBUTTONUP,0,MAKELPARAM(R.Left+8,(R.Top+R.Bottom)div 2));
        Check((Combo.ItemIndex=Row)and(Peer.ItemIndex=Row)and(Events.Changes>Changes),'clicking a scrolled item selects the requested option and synchronizes its peer');
        Check(not Combo.DroppedDown,'deliberate mouse selection closes the native popup');
        Selected:=Combo.ItemIndex;Scroll.VertScrollBar.Position:=0;Wheel(Combo.Handle);
        Check((Combo.ItemIndex=Selected)and(Peer.ItemIndex=Selected),'closed dropdown remains protected after a real popup selection');
        Check(Scroll.VertScrollBar.Position>0,'closed combo resumes scrolling the surrounding page');
      finally
        Combo.DroppedDown:=False;SetWindowLongPtrW(Info.hwndList,GWLP_WNDPROC,PtrInt(OriginalListProc));OriginalListProc:=nil;
      end;
      Scroll.VertScrollBar.Position:=0;Wheel(SpinEdit.Handle);Check(SpinEdit.Value=50,'wheel over numeric edit preserves value');Check(Scroll.VertScrollBar.Position>0,'numeric edit wheel scrolls the page');
      Arrow:=FindWindowExW(SpinEdit.Parent.Handle,0,'msctls_updown32',nil);Check(Arrow<>0,'test covers the native numeric arrow window');
      Scroll.VertScrollBar.Position:=0;Wheel(Arrow);Check(SpinEdit.Value=50,'wheel over numeric arrows preserves value');Check(Scroll.VertScrollBar.Position>0,'native arrow wheel reaches the page');
      Scroll.VertScrollBar.Position:=0;Wheel(Slider.Handle);Check(Slider.Position=50,'wheel over slider preserves value');Check(Scroll.VertScrollBar.Position>0,'slider wheel reaches the page');
      Combo.ItemIndex:=2;Check(Combo.ItemIndex=2,'deliberate dropdown selection remains available');SpinEdit.Value:=75;Check(SpinEdit.Value=75,'deliberate numeric entry remains available');Slider.Position:=75;Check(Slider.Position=75,'deliberate slider adjustment remains available');
      WriteLn('PASS ',Checks,' settings wheel isolation checks');
    finally F.Free;Events.Free;end;
  except on E:Exception do begin WriteLn('FAIL ',E.Message);Halt(1);end;end;
end.
