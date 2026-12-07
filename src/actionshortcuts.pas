unit ActionShortcuts;
{$mode objfpc}{$H+}{$codepage utf8}
interface
uses AppLanguage, Classes,SysUtils,Windows,fpjson;
type
  TEditorAction=(eaCopy,eaSave,eaUndo,eaRedo,eaPin,eaOCR,eaConfirm,eaCancel,
    eaInspectorHold,eaColorFormat,eaColorCopy,eaFrameDraw,eaFrameToolbar,
    eaFrameReselect,eaFrameSize,eaFrameFullscreen,eaFramePreset,eaFrameMove,eaFrameResize);
  TEditorKeyQuery=function(Key:Word):Boolean;
  TEditorChord=record Key:Word;Modifiers:TShiftState;end;
  TEditorChords=array of TEditorChord;
  TActionShortcuts=class
  private
    FData:TJSONObject;
    FChords:array[TEditorAction]of TEditorChords;
    FHold:TShiftState;FHoldEnabled:Boolean;FFormatKey,FCopyKey:Word;
    procedure Rebuild;
  public
    constructor Create;
    destructor Destroy;override;
    function Clone:TActionShortcuts;
    function Binding(Action:TEditorAction):string;
    procedure SetBinding(Action:TEditorAction;const Choice:string);
    procedure Choices(Action:TEditorAction;Items:TStrings);
    procedure ResetDefaults;
    function Validate(out Error:string):Boolean;
    function ValidateGlobal(const Keys:array of string;out Error:string):Boolean;
    procedure Save;
    function Matches(Action:TEditorAction;Key:Word;Shift:TShiftState):Boolean;
    function Index(Action:TEditorAction;Key:Word;Shift:TShiftState):Integer;
    function MenuKey(Action:TEditorAction;ItemIndex:Integer=-1):Word;
    function Caption(Action:TEditorAction):string;
    function InspectorHeld(Query:TEditorKeyQuery):Boolean;
    function InspectorSubkeyDown(Action:TEditorAction;Query:TEditorKeyQuery):Boolean;
  end;
function EditorActionName(Action:TEditorAction):string;
function EditorActionLabel(Action:TEditorAction):string;
function EditorChoiceID(Action:TEditorAction;Index:Integer):string;
function EditorShortcutMatches(Action:TEditorAction;Key:Word;Shift:TShiftState):Boolean;
function EditorShortcutIndex(Action:TEditorAction;Key:Word;Shift:TShiftState):Integer;
function EditorShortcutMenuKey(Action:TEditorAction;Index:Integer=-1):Word;
function EditorShortcutCaption(Action:TEditorAction):string;
function EditorInspectorHeld(Query:TEditorKeyQuery):Boolean;
function EditorInspectorSubkeyDown(Action:TEditorAction;Query:TEditorKeyQuery):Boolean;
procedure ReloadEditorShortcuts;

implementation
uses ConfigStore;
const
  Names:array[TEditorAction]of string=('copy','save','undo','redo','pin','ocr','confirm','cancel',
    'inspectorHold','colorFormat','colorCopy','frameDraw','frameToolbar','frameReselect',
    'frameSize','frameFullscreen','framePreset','frameMove','frameResize');
  Labels:array[TEditorAction]of string=('复制图像','保存图像','撤销','重做','贴到屏幕','提取文本','确认操作','取消 / 关闭',
    '像素放大镜（按住）','放大镜：切换颜色格式','放大镜：复制颜色','录像框：绘图','录像框：显示工具条','录像框：重新框选',
    '录像框：自定义尺寸','录像框：全屏','录像框：尺寸预设','录像框：移动位置','录像框：调整尺寸');
  Options:array[TEditorAction]of string=(
    'Ctrl+C;Ctrl+Shift+C;Ctrl+Insert;Alt+C;None',
    'Ctrl+S;Ctrl+Shift+S;Alt+S;F6;None',
    'Ctrl+Z;Ctrl+Shift+Z;Alt+Backspace;None',
    'Ctrl+Y;Ctrl+Shift+Z;Alt+Shift+Backspace;None',
    'Ctrl+T;Ctrl+Shift+T;Alt+T;F7;None',
    'O;Ctrl+O;Ctrl+Shift+O;F8;None',
    'Enter;Ctrl+Enter;Space;None',
    'Esc;Ctrl+Q;Alt+Q;None',
    'Alt;Ctrl+Alt;Alt+Shift;None',
    'Shift;Ctrl;F;None',
    'C;X;K;None',
    'Ctrl+Alt+D;Ctrl+D;Alt+D;F9;None',
    'Ctrl+Alt+H;Ctrl+H;Alt+H;F10;None',
    'Ctrl+Shift+F|Ctrl+F;Ctrl+F;Ctrl+R;Ctrl+Shift+R;Alt+R;None',
    'Ctrl+U;Ctrl+Shift+U;Alt+U;F11;None',
    'Ctrl+Enter;Alt+Enter;Ctrl+Shift+F11;F12;None',
    'Ctrl+Digits;Alt+Digits;Ctrl+Shift+Digits;None',
    'Arrows;Ctrl+Arrows;Alt+Arrows;WASD;Ctrl+WASD;None',
    'Shift+Arrows;Ctrl+Shift+Arrows;Alt+Shift+Arrows;Shift+WASD;None');
  // Selection=1, image editor=2, region/drawing frame=4, clock position=8.
  Scopes:array[TEditorAction]of Byte=(7,3,6,6,3,3,11,15,1,1,1,4,4,4,4,4,4,4,4);
var Active:TActionShortcuts;ActivePath:string;

function EditorActionName(Action:TEditorAction):string;begin Result:=Names[Action];end;
function EditorActionLabel(Action:TEditorAction):string;begin Result:=Tr(Labels[Action]);end;
function Part(const S:string;Index:Integer;Delimiter:Char):string;
var I,Start,N:Integer;
begin
  Result:='';Start:=1;N:=0;for I:=1 to Length(S)+1 do if(I>Length(S))or(S[I]=Delimiter)then begin
    if N=Index then Exit(Copy(S,Start,I-Start));Inc(N);Start:=I+1;
  end;
end;
function EditorChoiceID(Action:TEditorAction;Index:Integer):string;
begin Result:=Part(Options[Action],Index,';');end;
function KeyCode(const S:string):Word;
var N:Integer;U:string;
begin
  U:=UpperCase(Trim(S));Result:=0;
  if Length(U)=1 then Exit(Ord(U[1]));
  if(U<>'')and(U[1]='F')and TryStrToInt(Copy(U,2,9),N)and(N>=1)and(N<=24)then Exit(VK_F1+N-1);
  if U='ENTER'then Result:=VK_RETURN else if U='ESC'then Result:=VK_ESCAPE
  else if U='SPACE'then Result:=VK_SPACE else if U='TAB'then Result:=VK_TAB
  else if U='BACKSPACE'then Result:=VK_BACK else if U='INSERT'then Result:=VK_INSERT
  else if U='SHIFT'then Result:=VK_SHIFT else if U='CTRL'then Result:=VK_CONTROL else if U='ALT'then Result:=VK_MENU;
end;
function ModifiersOnly(const S:string):TShiftState;
var I:Integer;P:string;
begin
  Result:=[];I:=0;repeat P:=UpperCase(Trim(Part(S,I,'+')));Inc(I);
    if(P='CTRL')or(P='CONTROL')then Include(Result,ssCtrl)else if P='ALT'then Include(Result,ssAlt)else if P='SHIFT'then Include(Result,ssShift);
  until P='';
end;
function ParseChord(const S:string):TEditorChord;
var P:string;I:Integer;
begin
  Result.Key:=0;Result.Modifiers:=ModifiersOnly(S);I:=0;
  repeat P:=Trim(Part(S,I,'+'));Inc(I);
    if(P<>'')and not SameText(P,'Ctrl')and not SameText(P,'Control')and not SameText(P,'Shift')and not SameText(P,'Alt')then Result.Key:=KeyCode(P);
  until P='';
end;
procedure AddChord(var Chords:TEditorChords;Key:Word;Mods:TShiftState);
var N:Integer;
begin N:=Length(Chords);SetLength(Chords,N+1);Chords[N].Key:=Key;Chords[N].Modifiers:=Mods;end;
function DisplayChoice(const S:string):string;
begin
  if S='None'then Exit(Tr('停用'));Result:=StringReplace(S,'|',' / ',[rfReplaceAll]);
  Result:=StringReplace(Result,'Digits','1 … 9',[rfReplaceAll]);Result:=StringReplace(Result,'Arrows',Tr('方向键'),[rfReplaceAll]);
end;
function NormalModifiers(Shift:TShiftState):TShiftState;
begin Result:=Shift*[ssCtrl,ssAlt,ssShift,ssMeta,ssSuper,ssHyper,ssAltGr];end;
constructor TActionShortcuts.Create;
begin inherited Create;FData:=LoadConfigObject('actionShortcuts');Rebuild;end;
destructor TActionShortcuts.Destroy;begin FData.Free;inherited;end;
function TActionShortcuts.Clone:TActionShortcuts;
begin Result:=TActionShortcuts.Create;Result.FData.Free;Result.FData:=TJSONObject(FData.Clone);Result.Rebuild;end;
function TActionShortcuts.Binding(Action:TEditorAction):string;
var D:TJSONData;I:Integer;Candidate,Choice:string;
begin
  Result:=EditorChoiceID(Action,0);D:=FData.Find(Names[Action]);if(D=nil)or(D.JSONType<>jtString)then Exit;
  Candidate:=D.AsString;I:=0;repeat Choice:=EditorChoiceID(Action,I);Inc(I);if(Choice<>'')and SameText(Choice,Candidate)then Exit(Choice);until Choice='';
end;
procedure TActionShortcuts.SetBinding(Action:TEditorAction;const Choice:string);
var I,At:Integer;Candidate:string;
begin
  I:=0;repeat Candidate:=EditorChoiceID(Action,I);Inc(I);if SameText(Candidate,Choice)and(Candidate<>'')then begin
    At:=FData.IndexOfName(Names[Action]);if At>=0 then FData.Delete(At);FData.Add(Names[Action],Candidate);Rebuild;Exit;
  end;until Candidate='';raise Exception.Create(Tr('不支持的快捷键选项：')+Choice);
end;
procedure TActionShortcuts.Choices(Action:TEditorAction;Items:TStrings);
var I:Integer;Choice,Text:string;
begin Items.Clear;I:=0;repeat Choice:=EditorChoiceID(Action,I);Inc(I);if Choice<>''then begin
  Text:=DisplayChoice(Choice);if(Action in[eaColorFormat,eaColorCopy])and(Choice<>'None')and FHoldEnabled then Text:=DisplayChoice(Binding(eaInspectorHold))+'+'+Text;
  Items.Add(Text);
end;until Choice='';end;
procedure TActionShortcuts.ResetDefaults;
var Action:TEditorAction;At:Integer;
begin for Action:=Low(TEditorAction)to High(TEditorAction)do begin At:=FData.IndexOfName(Names[Action]);if At>=0 then FData.Delete(At);FData.Add(Names[Action],EditorChoiceID(Action,0));end;Rebuild;end;
procedure TActionShortcuts.Rebuild;
var Action:TEditorAction;Choice,P:string;Chord:TEditorChord;I,J:Integer;Mods:TShiftState;Keys:array[0..3]of Word;
begin
  FHoldEnabled:=Binding(eaInspectorHold)<>'None';FHold:=ModifiersOnly(Binding(eaInspectorHold));
  FFormatKey:=KeyCode(Binding(eaColorFormat));FCopyKey:=KeyCode(Binding(eaColorCopy));
  for Action:=Low(TEditorAction)to High(TEditorAction)do begin
    FChords[Action]:=nil;Choice:=Binding(Action);if Choice='None'then Continue;
    if Action=eaInspectorHold then Continue;
    if Action in[eaColorFormat,eaColorCopy]then begin
      if not FHoldEnabled then Continue;Mods:=FHold;I:=FFormatKey;if Action=eaColorCopy then I:=FCopyKey;
      if I=VK_SHIFT then begin Include(Mods,ssShift);I:=0;end else if I=VK_CONTROL then begin Include(Mods,ssCtrl);I:=0;end;
      AddChord(FChords[Action],I,Mods);Continue;
    end;
    if Action=eaFramePreset then begin Mods:=ModifiersOnly(Choice);for I:=0 to 8 do AddChord(FChords[Action],Ord('1')+I,Mods);Continue;end;
    if Action in[eaFrameMove,eaFrameResize]then begin
      Mods:=ModifiersOnly(Choice);Keys[0]:=VK_LEFT;Keys[1]:=VK_RIGHT;Keys[2]:=VK_UP;Keys[3]:=VK_DOWN;
      if Pos('WASD',Choice)>0 then begin Keys[0]:=Ord('A');Keys[1]:=Ord('D');Keys[2]:=Ord('W');Keys[3]:=Ord('S');end;
      for I:=0 to 3 do AddChord(FChords[Action],Keys[I],Mods);Continue;
    end;
    J:=0;repeat P:=Part(Choice,J,'|');Inc(J);if P<>''then begin Chord:=ParseChord(P);AddChord(FChords[Action],Chord.Key,Chord.Modifiers);end;until P='';
  end;
end;
function TActionShortcuts.Validate(out Error:string):Boolean;
var A,B:TEditorAction;I,J:Integer;Held:TShiftState;
begin
  Error:='';Result:=False;Held:=FHold;
  if FHoldEnabled and(((FFormatKey=VK_SHIFT)and(ssShift in Held))or((FFormatKey=VK_CONTROL)and(ssCtrl in Held)))then begin
    Error:=Tr('颜色格式的触发键已经包含在放大镜按住键中，请选择另一个触发键。');Exit;
  end;
  for A:=Low(TEditorAction)to Pred(High(TEditorAction))do for B:=Succ(A)to High(TEditorAction)do
    if(Scopes[A]and Scopes[B])<>0 then for I:=0 to High(FChords[A])do for J:=0 to High(FChords[B])do
      if(FChords[A][I].Key=FChords[B][J].Key)and(FChords[A][I].Modifiers=FChords[B][J].Modifiers)then begin
        Error:=Tr(Labels[A])+Tr('与')+Tr(Labels[B])+Tr('的快捷键冲突。');Exit;
      end;
  Result:=True;
end;
function TActionShortcuts.ValidateGlobal(const Keys:array of string;out Error:string):Boolean;
var I:Integer;Action:TEditorAction;Chord:TEditorChord;
begin
  Result:=False;Error:='';if not Validate(Error)then Exit;
  for I:=0 to High(Keys)do begin
    if(Pos('WIN',UpperCase(Keys[I]))>0)or(Trim(Keys[I])='')then Continue;
    Chord:=ParseChord(Keys[I]);if Chord.Key=0 then Continue;
    for Action:=Low(TEditorAction)to High(TEditorAction)do if Matches(Action,Chord.Key,Chord.Modifiers)then begin
      Error:=Tr(Labels[Action])+Tr('与全局快捷键 ')+Keys[I]+Tr(' 冲突。');Exit;
    end;
  end;
  Result:=True;
end;
procedure TActionShortcuts.Save;
var Error:string;
begin if not Validate(Error)then raise Exception.Create(Error);SaveConfigValue('actionShortcuts',FData);ReloadEditorShortcuts;end;
function TActionShortcuts.Index(Action:TEditorAction;Key:Word;Shift:TShiftState):Integer;
var I:Integer;
begin Result:=-1;if Key=0 then Exit;Shift:=NormalModifiers(Shift);for I:=0 to High(FChords[Action])do if(FChords[Action][I].Key=Key)and(FChords[Action][I].Modifiers=Shift)then Exit(I);end;
function TActionShortcuts.Matches(Action:TEditorAction;Key:Word;Shift:TShiftState):Boolean;
begin Result:=Index(Action,Key,Shift)>=0;end;
function TActionShortcuts.MenuKey(Action:TEditorAction;ItemIndex:Integer):Word;
var Chord:TEditorChord;
begin
  Result:=0;if ItemIndex<0 then ItemIndex:=0;if ItemIndex>High(FChords[Action])then Exit;
  Chord:=FChords[Action][ItemIndex];if Chord.Key=0 then Exit;Result:=Chord.Key;
  if ssShift in Chord.Modifiers then Result:=Result or $2000;if ssCtrl in Chord.Modifiers then Result:=Result or $4000;
  if ssAlt in Chord.Modifiers then Result:=Result or $8000;
end;
function TActionShortcuts.Caption(Action:TEditorAction):string;
begin
  Result:=DisplayChoice(Binding(Action));if Action in[eaColorFormat,eaColorCopy]then begin
    if not FHoldEnabled or(Binding(Action)='None')then Exit(Tr('停用'));Result:=DisplayChoice(Binding(eaInspectorHold))+'+'+Result;
  end;
end;
function TActionShortcuts.InspectorHeld(Query:TEditorKeyQuery):Boolean;
begin
  Result:=FHoldEnabled and Assigned(Query);if not Result then Exit;
  if ssAlt in FHold then Result:=Result and Query(VK_MENU);if ssCtrl in FHold then Result:=Result and Query(VK_CONTROL);
  if ssShift in FHold then Result:=Result and Query(VK_SHIFT);
end;
function TActionShortcuts.InspectorSubkeyDown(Action:TEditorAction;Query:TEditorKeyQuery):Boolean;
var Key:Word;
begin
  Result:=False;if not(Action in[eaColorFormat,eaColorCopy])or not InspectorHeld(Query)then Exit;
  Key:=FFormatKey;if Action=eaColorCopy then Key:=FCopyKey;if Key<>0 then Result:=Query(Key);
end;
procedure ReloadEditorShortcuts;
begin FreeAndNil(Active);ActivePath:='';end;
function Current:TActionShortcuts;
var Path:string;
begin Path:=UnifiedConfigFileName;if(Active=nil)or(ActivePath<>Path)then begin FreeAndNil(Active);Active:=TActionShortcuts.Create;ActivePath:=Path;end;Result:=Active;end;
function EditorShortcutMatches(Action:TEditorAction;Key:Word;Shift:TShiftState):Boolean;begin Result:=Current.Matches(Action,Key,Shift);end;
function EditorShortcutIndex(Action:TEditorAction;Key:Word;Shift:TShiftState):Integer;begin Result:=Current.Index(Action,Key,Shift);end;
function EditorShortcutMenuKey(Action:TEditorAction;Index:Integer):Word;begin Result:=Current.MenuKey(Action,Index);end;
function EditorShortcutCaption(Action:TEditorAction):string;begin Result:=Current.Caption(Action);end;
function EditorInspectorHeld(Query:TEditorKeyQuery):Boolean;begin Result:=Current.InspectorHeld(Query);end;
function EditorInspectorSubkeyDown(Action:TEditorAction;Query:TEditorKeyQuery):Boolean;begin Result:=Current.InspectorSubkeyDown(Action,Query);end;
finalization
  Active.Free;
end.
