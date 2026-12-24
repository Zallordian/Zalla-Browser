!include "nsDialogs.nsh"
!include "LogicLib.nsh"
!include "WinMessages.nsh"
ManifestDPIAware true

!define MUI_BGCOLOR "120E12"
!define MUI_TEXTCOLOR "F6F3F4"
!define MUI_HEADER_BGCOLOR "120E12"
!define MUI_HEADER_TEXTCOLOR "FFFFFF"
!define MUI_BRANDINGTEXT "Zalla"
!define MUI_CUSTOMFUNCTION_GUIINIT ZallaGuiInit
!define MUI_CUSTOMFUNCTION_UNGUIINIT un.ZallaGuiInit
!define MUI_INSTFILESPAGE_COLORS "F6F3F4 120E12"
!define MUI_FINISHPAGE_TITLE "Zalla is ready"
!define MUI_FINISHPAGE_TEXT "Zalla is installed for your Windows account. You will find it in the Start menu and on the desktop."
!define MUI_FINISHPAGE_RUN_TEXT "Start browsing"
!define MUI_UNFINISHPAGE_TITLE "Zalla has left this PC"
!define MUI_UNFINISHPAGE_TEXT "Thanks for trying Zalla. You can install it again whenever you want."

!macro customInstallMode
  StrCpy $isForceCurrentInstall "1"
!macroend

!macro customWelcomePage
  Page custom ZallaWelcomeCreate ZallaWelcomeLeave
!macroend

!macro customPageAfterChangeDir
  !define MUI_PAGE_CUSTOMFUNCTION_SHOW ZallaInstShow
  !define MUI_PAGE_CUSTOMFUNCTION_LEAVE ZallaInstLeave
!macroend

!macro customFinishPage
  Page custom ZallaFinishCreate ZallaFinishLeave

  Function ZallaFinishLeave
    ${If} $ZallaRunOn == 1
      Call ZallaStartApp
    ${EndIf}
  FunctionEnd

  Function ZallaStartApp
    ${if} ${isUpdated}
      StrCpy $1 "--updated"
    ${else}
      StrCpy $1 ""
    ${endif}
    ${StdUtils.ExecShellAsUser} $0 "$launchLink" "open" "$1"
  FunctionEnd
!macroend

Var ZallaWelcomeDialog
Var ZallaInner
Var ZallaProgress
Var ZallaStatus
Var ZallaFill
Var ZallaArtReady
Var ZallaPageImage
Var ZallaRunBox
Var ZallaRunOn
Var ZallaCheckImage

Function ZallaHideChrome
  GetDlgItem $0 $HWNDPARENT 1034
  ShowWindow $0 ${SW_HIDE}
  GetDlgItem $0 $HWNDPARENT 1035
  ShowWindow $0 ${SW_HIDE}
  GetDlgItem $0 $HWNDPARENT 1036
  ShowWindow $0 ${SW_HIDE}
  GetDlgItem $0 $HWNDPARENT 1037
  ShowWindow $0 ${SW_HIDE}
  GetDlgItem $0 $HWNDPARENT 1046
  ShowWindow $0 ${SW_HIDE}
  GetDlgItem $0 $HWNDPARENT 1039
  ShowWindow $0 ${SW_HIDE}
  GetDlgItem $0 $HWNDPARENT 1045
  ShowWindow $0 ${SW_HIDE}
FunctionEnd

Function ZallaStyleOne
  ${If} $R1 = 0
    Return
  ${EndIf}
  System::Call 'uxtheme::SetWindowTheme(p R1, w " ", w " ")'
  SetCtlColors $R1 0xF7F2F4 0x32282C
FunctionEnd

Function ZallaStyleButtons
  GetDlgItem $R1 $HWNDPARENT 1
  Call ZallaStyleOne
  GetDlgItem $R1 $HWNDPARENT 2
  Call ZallaStyleOne
  GetDlgItem $R1 $HWNDPARENT 3
  Call ZallaStyleOne
FunctionEnd

Function ZallaFit
  Push $R1
  Push $R2
  Push $R3
  Push $R4
  Push $R5
  Push $R6
  Push $R7
  Push $R8
  Push $R9
  System::Alloc 16
  Pop $R1
  GetDlgItem $R2 $HWNDPARENT 2
  System::Call 'user32::GetWindowRect(p R2, p R1) i.R3'
  System::Call '*$R1(i.R4, i.R5, i.R6, i.R7)'
  System::Alloc 8
  Pop $R2
  System::Call '*$R2(i R6, i R7)'
  System::Call 'user32::ScreenToClient(p $HWNDPARENT, p R2) i.R3'
  System::Call '*$R2(i.R6, i.R7)'
  System::Free $R2
  IntOp $R6 $R6 + 20
  IntOp $R7 $R7 + 18
  System::Call 'user32::GetClientRect(p $HWNDPARENT, p R1) i.R3'
  System::Call '*$R1(i, i, i.R8, i.R9)'
  StrCpy $R4 0
  StrCpy $R5 0
  ${If} $R6 > $R8
    IntOp $R4 $R6 - $R8
  ${EndIf}
  ${If} $R7 > $R9
    IntOp $R5 $R7 - $R9
  ${EndIf}
  ${If} $R4 > 0
  ${OrIf} $R5 > 0
    System::Call 'user32::GetWindowRect(p $HWNDPARENT, p R1) i.R3'
    System::Call '*$R1(i.R2, i.R3, i.R6, i.R7)'
    IntOp $R6 $R6 - $R2
    IntOp $R6 $R6 + $R4
    IntOp $R7 $R7 - $R3
    IntOp $R7 $R7 + $R5
    System::Call 'user32::SetWindowPos(p $HWNDPARENT, p 0, i 0, i 0, i R6, i R7, i 0x16) i.R2'
  ${EndIf}
  GetDlgItem $R2 $HWNDPARENT 1
  System::Call 'user32::GetWindowRect(p R2, p R1) i.R3'
  System::Call '*$R1(i.R4, i.R5, i, i)'
  System::Alloc 8
  Pop $R2
  System::Call '*$R2(i R4, i R5)'
  System::Call 'user32::ScreenToClient(p $HWNDPARENT, p R2) i.R3'
  System::Call '*$R2(i, i.R5)'
  System::Free $R2
  System::Call 'user32::GetClientRect(p $HWNDPARENT, p R1) i.R3'
  System::Call '*$R1(i, i, i.R8, i.R9)'
  System::Free $R1
  IntOp $R5 $R5 - 12
  ${If} $R5 < 180
    StrCpy $R5 180
  ${EndIf}
  System::Call 'user32::SetWindowPos(p r0, p 0, i 0, i 0, i R8, i R5, i 0x14) i.R2'
  Pop $R9
  Pop $R8
  Pop $R7
  Pop $R6
  Pop $R5
  Pop $R4
  Pop $R3
  Pop $R2
  Pop $R1
  Call ZallaStyleButtons
FunctionEnd

Function ZallaEnsureArt
  ${If} $ZallaArtReady == 1
    Return
  ${EndIf}
  InitPluginsDir
  File "/oname=$PLUGINSDIR\page.bmp" "${PROJECT_DIR}\nsis\page.bmp"
  File "/oname=$PLUGINSDIR\hero.bmp" "${PROJECT_DIR}\nsis\hero.bmp"
  File "/oname=$PLUGINSDIR\check-on.bmp" "${PROJECT_DIR}\nsis\check-on.bmp"
  File "/oname=$PLUGINSDIR\check-off.bmp" "${PROJECT_DIR}\nsis\check-off.bmp"
  StrCpy $ZallaArtReady 1
FunctionEnd

Function ZallaBackdrop
  Call ZallaEnsureArt
  ${NSD_CreateBitmap} 262 56 210 150 ""
  Pop $1
  ${NSD_SetImage} $1 "$PLUGINSDIR\hero.bmp" $ZallaPageImage
FunctionEnd

Function ZallaGuiInit
  SetCtlColors $HWNDPARENT 0xF6F3F4 0x120E12
  Call ZallaHideChrome
  Call ZallaStyleButtons
  GetDlgItem $0 $HWNDPARENT 1044
  SetCtlColors $0 0xC8B8BE 0x120E12
FunctionEnd

Function un.ZallaGuiInit
  SetCtlColors $HWNDPARENT 0xF6F3F4 0x120E12
  Call un.ZallaHideChrome
  Call un.ZallaStyleButtons
  GetDlgItem $0 $HWNDPARENT 1044
  SetCtlColors $0 0xC8B8BE 0x120E12
  ${NSD_CreateTimer} un.ZallaPaint 250
FunctionEnd

Function un.ZallaHideChrome
  GetDlgItem $0 $HWNDPARENT 1034
  ShowWindow $0 ${SW_HIDE}
  GetDlgItem $0 $HWNDPARENT 1035
  ShowWindow $0 ${SW_HIDE}
  GetDlgItem $0 $HWNDPARENT 1036
  ShowWindow $0 ${SW_HIDE}
  GetDlgItem $0 $HWNDPARENT 1037
  ShowWindow $0 ${SW_HIDE}
  GetDlgItem $0 $HWNDPARENT 1039
  ShowWindow $0 ${SW_HIDE}
  GetDlgItem $0 $HWNDPARENT 1045
  ShowWindow $0 ${SW_HIDE}
FunctionEnd

Function un.ZallaPaint
  FindWindow $0 "#32770" "" $HWNDPARENT
  ${If} $0 = 0
    Return
  ${EndIf}
  Call un.ZallaFit
  SetCtlColors $0 0xF6F3F4 0x120E12
  GetDlgItem $1 $0 1004
  ${If} $1 <> 0
    SetAutoClose true
    System::Call 'uxtheme::SetWindowTheme(p r1, w "", w "")'
    SendMessage $1 0x409 0 0x4F3BE3
    SendMessage $1 0x401 0 0x2A2428
  ${EndIf}
  GetDlgItem $1 $0 1027
  ${If} $1 <> 0
    SetCtlColors $1 0xF6F3F4 0x120E12
  ${EndIf}
  GetDlgItem $1 $0 1048
  ShowWindow $1 ${SW_HIDE}
  GetDlgItem $1 $0 1200
  ShowWindow $1 ${SW_HIDE}
  GetDlgItem $1 $0 1201
  ${If} $1 <> 0
    SetCtlColors $1 0xFFFFFF 0x120E12
    System::Call 'user32::SetWindowPos(p r1, i 0, i 28, i 36, i 440, i 36, i 0x14)'
  ${EndIf}
  GetDlgItem $1 $0 1202
  ${If} $1 <> 0
    SetCtlColors $1 0xF6F3F4 0x120E12
    System::Call 'user32::SetWindowPos(p r1, i 0, i 28, i 80, i 440, i 72, i 0x14)'
  ${EndIf}
FunctionEnd

Function un.ZallaStyleOne
  ${If} $R1 = 0
    Return
  ${EndIf}
  System::Call 'uxtheme::SetWindowTheme(p R1, w " ", w " ")'
  SetCtlColors $R1 0xF7F2F4 0x32282C
FunctionEnd

Function un.ZallaStyleButtons
  GetDlgItem $R1 $HWNDPARENT 1
  Call un.ZallaStyleOne
  GetDlgItem $R1 $HWNDPARENT 2
  Call un.ZallaStyleOne
  GetDlgItem $R1 $HWNDPARENT 3
  Call un.ZallaStyleOne
FunctionEnd

Function un.ZallaFit
  Push $R1
  Push $R2
  Push $R3
  Push $R4
  Push $R5
  Push $R6
  Push $R7
  Push $R8
  Push $R9
  System::Alloc 16
  Pop $R1
  GetDlgItem $R2 $HWNDPARENT 2
  System::Call 'user32::GetWindowRect(p R2, p R1) i.R3'
  System::Call '*$R1(i.R4, i.R5, i.R6, i.R7)'
  System::Alloc 8
  Pop $R2
  System::Call '*$R2(i R6, i R7)'
  System::Call 'user32::ScreenToClient(p $HWNDPARENT, p R2) i.R3'
  System::Call '*$R2(i.R6, i.R7)'
  System::Free $R2
  IntOp $R6 $R6 + 20
  IntOp $R7 $R7 + 18
  System::Call 'user32::GetClientRect(p $HWNDPARENT, p R1) i.R3'
  System::Call '*$R1(i, i, i.R8, i.R9)'
  StrCpy $R4 0
  StrCpy $R5 0
  ${If} $R6 > $R8
    IntOp $R4 $R6 - $R8
  ${EndIf}
  ${If} $R7 > $R9
    IntOp $R5 $R7 - $R9
  ${EndIf}
  ${If} $R4 > 0
  ${OrIf} $R5 > 0
    System::Call 'user32::GetWindowRect(p $HWNDPARENT, p R1) i.R3'
    System::Call '*$R1(i.R2, i.R3, i.R6, i.R7)'
    IntOp $R6 $R6 - $R2
    IntOp $R6 $R6 + $R4
    IntOp $R7 $R7 - $R3
    IntOp $R7 $R7 + $R5
    System::Call 'user32::SetWindowPos(p $HWNDPARENT, p 0, i 0, i 0, i R6, i R7, i 0x16) i.R2'
  ${EndIf}
  GetDlgItem $R2 $HWNDPARENT 1
  System::Call 'user32::GetWindowRect(p R2, p R1) i.R3'
  System::Call '*$R1(i.R4, i.R5, i, i)'
  System::Alloc 8
  Pop $R2
  System::Call '*$R2(i R4, i R5)'
  System::Call 'user32::ScreenToClient(p $HWNDPARENT, p R2) i.R3'
  System::Call '*$R2(i, i.R5)'
  System::Free $R2
  System::Call 'user32::GetClientRect(p $HWNDPARENT, p R1) i.R3'
  System::Call '*$R1(i, i, i.R8, i.R9)'
  System::Free $R1
  IntOp $R5 $R5 - 12
  ${If} $R5 < 180
    StrCpy $R5 180
  ${EndIf}
  System::Call 'user32::SetWindowPos(p r0, p 0, i 0, i 0, i R8, i R5, i 0x14) i.R2'
  Pop $R9
  Pop $R8
  Pop $R7
  Pop $R6
  Pop $R5
  Pop $R4
  Pop $R3
  Pop $R2
  Pop $R1
  Call un.ZallaStyleButtons
FunctionEnd

Function ZallaWelcomeCreate
  nsDialogs::Create 1018
  Pop $ZallaWelcomeDialog
  StrCpy $0 $ZallaWelcomeDialog
  Call ZallaFit
  SetCtlColors $ZallaWelcomeDialog 0xF6F3F4 0x120E12
  Call ZallaBackdrop

  ${NSD_CreateLabel} 28 36 230 22 "ZALLA"
  Pop $0
  SetCtlColors $0 0xFF5A6E 0x120E12
  CreateFont $1 "Segoe UI" 11 700
  SendMessage $0 ${WM_SETFONT} $1 0

  ${NSD_CreateLabel} 28 60 240 30 "Welcome to Zalla"
  Pop $0
  SetCtlColors $0 0xFFFFFF 0x120E12
  CreateFont $1 "Segoe UI" 16 700
  SendMessage $0 ${WM_SETFONT} $1 0

  ${NSD_CreateLabel} 28 98 230 88 "Private by default. Beautiful by design.$\r$\n$\r$\nThis installs Zalla just for you, with a Start menu shortcut and a desktop shortcut."
  Pop $0
  SetCtlColors $0 0xF6F3F4 0x120E12
  CreateFont $1 "Segoe UI" 10 400
  SendMessage $0 ${WM_SETFONT} $1 0

  GetDlgItem $0 $HWNDPARENT 1
  SendMessage $0 ${WM_SETTEXT} 0 "STR:&Next >"
  GetDlgItem $0 $HWNDPARENT 3
  ShowWindow $0 ${SW_HIDE}
  nsDialogs::Show
FunctionEnd

Function ZallaWelcomeLeave
FunctionEnd

Function ZallaInstShow
  SetAutoClose true
  FindWindow $0 "#32770" "" $HWNDPARENT
  StrCpy $ZallaInner $0
  Call ZallaFit
  SetCtlColors $ZallaInner 0xF6F3F4 0x120E12
  GetDlgItem $ZallaProgress $ZallaInner 1004
  ShowWindow $ZallaProgress ${SW_HIDE}
  GetDlgItem $R3 $ZallaInner 1027
  ShowWindow $R3 ${SW_HIDE}
  GetDlgItem $R3 $ZallaInner 1006
  ShowWindow $R3 ${SW_HIDE}
  Call ZallaEnsureArt
  System::Call 'user32::LoadImage(p 0, t "$PLUGINSDIR\hero.bmp", i 0, i 210, i 150, i 0x10) p.R4'
  System::Call 'user32::CreateWindowEx(i 0, t "STATIC", t "", i 0x5000000E, i 262, i 48, i 210, i 150, p $ZallaInner, p 0, p 0, p 0) p.R5'
  SendMessage $R5 0x0172 0 $R4

  System::Call 'user32::CreateWindowEx(i 0, t "STATIC", t "ZALLA", i 0x50000000, i 28, i 28, i 210, i 18, p $ZallaInner, p 0, p 0, p 0) p.R5'
  SetCtlColors $R5 0xFF5A6E 0x120E12
  CreateFont $1 "Segoe UI" 10 700
  SendMessage $R5 ${WM_SETFONT} $1 0

  System::Call 'user32::CreateWindowEx(i 0, t "STATIC", t "Installing Zalla", i 0x50000000, i 28, i 50, i 220, i 26, p $ZallaInner, p 0, p 0, p 0) p.R5'
  SetCtlColors $R5 0xFFFFFF 0x120E12
  CreateFont $1 "Segoe UI" 16 700
  SendMessage $R5 ${WM_SETFONT} $1 0

  System::Call 'user32::CreateWindowEx(i 0, t "STATIC", t "Copying files 0%", i 0x50000000, i 28, i 82, i 220, i 18, p $ZallaInner, p 0, p 0, p 0) p.R5'
  StrCpy $ZallaStatus $R5
  SetCtlColors $ZallaStatus 0xF6F3F4 0x120E12
  CreateFont $1 "Segoe UI" 10 400
  SendMessage $ZallaStatus ${WM_SETFONT} $1 0

  System::Call 'user32::CreateWindowEx(i 0, t "STATIC", t "", i 0x50000000, i 28, i 106, i 220, i 8, p $ZallaInner, p 0, p 0, p 0) p.R5'
  SetCtlColors $R5 0x2A2428 0x2A2428
  System::Call 'user32::CreateWindowEx(i 0, t "STATIC", t "", i 0x50000000, i 28, i 106, i 16, i 8, p $ZallaInner, p 0, p 0, p 0) p.R5'
  StrCpy $ZallaFill $R5
  SetCtlColors $ZallaFill 0xFFFFFF 0xE33B4F

  System::Call 'user32::CreateWindowEx(i 0, t "STATIC", t "Brave Search is ready when you are. You can switch engines later.", i 0x50000000, i 28, i 122, i 220, i 28, p $ZallaInner, p 0, p 0, p 0) p.R5'
  SetCtlColors $R5 0xC8B8BE 0x120E12
  CreateFont $1 "Segoe UI" 9 400
  SendMessage $R5 ${WM_SETFONT} $1 0

  ${NSD_CreateTimer} ZallaInstTick 200
  Sleep 500
FunctionEnd

Function ZallaInstLeave
  ${NSD_KillTimer} ZallaInstTick
FunctionEnd

Function ZallaInstTick
  SendMessage $ZallaProgress 0x408 0 0 $R6
  SendMessage $ZallaProgress 0x407 0 0 $R7
  ${If} $R7 <= 0
    StrCpy $R8 0
  ${Else}
    IntOp $R8 $R7 / 100
    ${If} $R8 < 1
      StrCpy $R8 1
    ${EndIf}
    IntOp $R8 $R6 / $R8
  ${EndIf}
  ${If} $R8 > 100
    StrCpy $R8 100
  ${EndIf}
  IntOp $R9 $R8 * 220
  IntOp $R9 $R9 / 100
  ${If} $R9 < 14
    StrCpy $R9 14
  ${EndIf}
  System::Call 'user32::SetWindowPos(p $ZallaFill, p 0, i 28, i 106, i R9, i 8, i 0x14) i.R6'
  SendMessage $ZallaStatus ${WM_SETTEXT} 0 "STR:Copying files $R8%"
FunctionEnd

Function ZallaFinishCreate
  StrCpy $ZallaRunOn 1
  nsDialogs::Create 1018
  Pop $0
  Call ZallaFit
  SetCtlColors $0 0xF6F3F4 0x120E12
  Call ZallaBackdrop

  ${NSD_CreateLabel} 28 40 210 20 "ZALLA"
  Pop $0
  SetCtlColors $0 0xFF5A6E 0x120E12
  CreateFont $1 "Segoe UI" 11 700
  SendMessage $0 ${WM_SETFONT} $1 0

  ${NSD_CreateLabel} 28 64 220 56 "Zalla is ready"
  Pop $0
  SetCtlColors $0 0xFFFFFF 0x120E12
  CreateFont $1 "Segoe UI" 20 700
  SendMessage $0 ${WM_SETFONT} $1 0

  ${NSD_CreateLabel} 28 128 220 56 "Zalla is installed for your Windows account. You will find it in the Start menu and on the desktop."
  Pop $0
  SetCtlColors $0 0xF6F3F4 0x120E12

  ${NSD_CreateBitmap} 28 196 32 32 ""
  Pop $ZallaRunBox
  ${NSD_SetImage} $ZallaRunBox "$PLUGINSDIR\check-on.bmp" $ZallaCheckImage
  ${NSD_OnClick} $ZallaRunBox ZallaToggleRun

  ${NSD_CreateLabel} 68 202 180 24 "Start browsing"
  Pop $0
  SetCtlColors $0 0xF6F3F4 0x120E12
  ${NSD_OnClick} $0 ZallaToggleRun

  GetDlgItem $0 $HWNDPARENT 1
  SendMessage $0 ${WM_SETTEXT} 0 "STR:&Finish"
  GetDlgItem $0 $HWNDPARENT 3
  ShowWindow $0 ${SW_SHOW}
  nsDialogs::Show
FunctionEnd

Function ZallaToggleRun
  ${If} $ZallaRunOn == 1
    StrCpy $ZallaRunOn 0
    ${NSD_SetImage} $ZallaRunBox "$PLUGINSDIR\check-off.bmp" $ZallaCheckImage
  ${Else}
    StrCpy $ZallaRunOn 1
    ${NSD_SetImage} $ZallaRunBox "$PLUGINSDIR\check-on.bmp" $ZallaCheckImage
  ${EndIf}
FunctionEnd

!ifdef BUILD_UNINSTALLER
  Var ZallaDeleteData
  Var ZallaDeleteBox
  Var ZallaDeleteImage

  Function un.ZallaEnsureArt
    InitPluginsDir
    File "/oname=$PLUGINSDIR\page.bmp" "${PROJECT_DIR}\nsis\page.bmp"
    File "/oname=$PLUGINSDIR\hero.bmp" "${PROJECT_DIR}\nsis\hero.bmp"
    File "/oname=$PLUGINSDIR\check-on.bmp" "${PROJECT_DIR}\nsis\check-on.bmp"
    File "/oname=$PLUGINSDIR\check-off.bmp" "${PROJECT_DIR}\nsis\check-off.bmp"
  FunctionEnd

  Function un.ZallaByeCreate
    StrCpy $ZallaDeleteData 0
    Call un.ZallaEnsureArt
    nsDialogs::Create 1018
    Pop $0
    Call un.ZallaFit
    SetCtlColors $0 0xF6F3F4 0x120E12
    ${NSD_CreateBitmap} 262 56 210 150 ""
    Pop $1
    ${NSD_SetImage} $1 "$PLUGINSDIR\hero.bmp" $2

    ${NSD_CreateLabel} 28 36 230 22 "ZALLA"
    Pop $1
    SetCtlColors $1 0xE33B4F 0x120E12
    CreateFont $2 "Segoe UI" 11 700
    SendMessage $1 ${WM_SETFONT} $2 0

    ${NSD_CreateLabel} 28 60 240 30 "Before you go"
    Pop $1
    SetCtlColors $1 0xFFFFFF 0x120E12
    CreateFont $2 "Segoe UI" 16 700
    SendMessage $1 ${WM_SETFONT} $2 0

    ${NSD_CreateLabel} 28 98 230 50 "Zalla will be removed, including the Start menu and desktop shortcuts."
    Pop $1
    SetCtlColors $1 0xF6F3F4 0x120E12

    ${NSD_CreateBitmap} 28 160 32 32 ""
    Pop $ZallaDeleteBox
    ${NSD_SetImage} $ZallaDeleteBox "$PLUGINSDIR\check-off.bmp" $ZallaDeleteImage
    ${NSD_OnClick} $ZallaDeleteBox un.ZallaToggleDelete

    ${NSD_CreateLabel} 68 166 200 36 "Also delete bookmarks, history, and other browsing data"
    Pop $1
    SetCtlColors $1 0xF6F3F4 0x120E12
    ${NSD_OnClick} $1 un.ZallaToggleDelete

    GetDlgItem $1 $HWNDPARENT 1
    SendMessage $1 ${WM_SETTEXT} 0 "STR:&Uninstall"
    nsDialogs::Show
  FunctionEnd

  Function un.ZallaToggleDelete
    ${If} $ZallaDeleteData == 1
      StrCpy $ZallaDeleteData 0
      ${NSD_SetImage} $ZallaDeleteBox "$PLUGINSDIR\check-off.bmp" $ZallaDeleteImage
    ${Else}
      StrCpy $ZallaDeleteData 1
      ${NSD_SetImage} $ZallaDeleteBox "$PLUGINSDIR\check-on.bmp" $ZallaDeleteImage
    ${EndIf}
  FunctionEnd

  Function un.ZallaByeLeave
  FunctionEnd

  Function un.ZallaUnfinishShow
    FindWindow $0 "#32770" "" $HWNDPARENT
    ${If} $0 = 0
      Return
    ${EndIf}
    Call un.ZallaFit
    SetCtlColors $0 0xF6F3F4 0x120E12
    GetDlgItem $1 $0 1048
    ShowWindow $1 ${SW_HIDE}
    GetDlgItem $1 $0 1200
    ShowWindow $1 ${SW_HIDE}
    GetDlgItem $1 $0 1201
    SetCtlColors $1 0xFFFFFF 0x120E12
    GetDlgItem $1 $0 1202
    SetCtlColors $1 0xF6F3F4 0x120E12
  FunctionEnd
!endif

!macro customUnWelcomePage
  UninstPage custom un.ZallaByeCreate un.ZallaByeLeave
!macroend

!macro customUninstallPage
  !define MUI_PAGE_CUSTOMFUNCTION_SHOW un.ZallaUnfinishShow
!macroend

!macro customUnInstall
  Sleep 1200
  ${If} $ZallaDeleteData == 1
    RMDir /r "$APPDATA\Zalla"
    RMDir /r "$LOCALAPPDATA\Zalla"
    RMDir /r "$APPDATA\zalla-desktop"
    RMDir /r "$LOCALAPPDATA\zalla-desktop"
  ${EndIf}
!macroend
