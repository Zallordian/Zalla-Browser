!include "nsDialogs.nsh"
!include "LogicLib.nsh"
!include "WinMessages.nsh"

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
!macroend

!macro customFinishPage
  !define MUI_PAGE_CUSTOMFUNCTION_SHOW ZallaFinishShow
  !insertmacro MUI_PAGE_FINISH
!macroend

Var ZallaWelcomeDialog

Function ZallaGuiInit
  SetCtlColors $HWNDPARENT 0xF6F3F4 0x120E12
  GetDlgItem $0 $HWNDPARENT 1044
  SetCtlColors $0 0xC8B8BE 0x120E12
  GetDlgItem $0 $HWNDPARENT 1039
  ShowWindow $0 ${SW_HIDE}
  GetDlgItem $0 $HWNDPARENT 1045
  ShowWindow $0 ${SW_HIDE}
FunctionEnd

Function un.ZallaGuiInit
  SetCtlColors $HWNDPARENT 0xF6F3F4 0x120E12
  GetDlgItem $0 $HWNDPARENT 1044
  SetCtlColors $0 0xC8B8BE 0x120E12
FunctionEnd

Function ZallaWelcomeCreate
  nsDialogs::Create 1018
  Pop $ZallaWelcomeDialog
  SetCtlColors $ZallaWelcomeDialog 0xF6F3F4 0x120E12
  System::Call 'user32::SetWindowLong(p $ZallaWelcomeDialog, i -20, i 0)'

  ${NSD_CreateLabel} 18u 28u 86% 12u "ZALLA"
  Pop $0
  SetCtlColors $0 0xFF5A6E 0x120E12
  CreateFont $1 "Segoe UI" 11 700
  SendMessage $0 ${WM_SETFONT} $1 0

  ${NSD_CreateLabel} 18u 44u 86% 28u "Welcome to Zalla"
  Pop $0
  SetCtlColors $0 0xFFFFFF 0x120E12
  CreateFont $1 "Segoe UI" 20 700
  SendMessage $0 ${WM_SETFONT} $1 0

  ${NSD_CreateLabel} 18u 76u 86% 40u "Private by default. Beautiful by design.$\r$\n$\r$\nThis installs Zalla just for you, with a Start menu shortcut and a desktop shortcut."
  Pop $0
  SetCtlColors $0 0xF6F3F4 0x120E12
  CreateFont $1 "Segoe UI" 10 400
  SendMessage $0 ${WM_SETFONT} $1 0

  nsDialogs::Show
FunctionEnd

Function ZallaWelcomeLeave
FunctionEnd

Function ZallaInstShow
  FindWindow $R0 "#32770" "" $HWNDPARENT
  SetCtlColors $R0 0xF6F3F4 0x120E12
  GetDlgItem $R1 $R0 1004
  System::Call 'uxtheme::SetWindowTheme(i R1, w " ", w " ")'
  SendMessage $R1 0x409 0 0x4F3BE3
  SendMessage $R1 0x401 0 0x2A2428
  GetDlgItem $R2 $R0 1027
  SendMessage $R2 ${WM_SETTEXT} 0 "STR:Copying files"
  SetCtlColors $R2 0xF6F3F4 0x120E12
  GetDlgItem $R3 $R0 1006
  ShowWindow $R3 ${SW_HIDE}
  System::Call 'user32::CreateWindowEx(i 0, w "STATIC", w "Tip: Brave Search is ready when you are. You can switch engines later.", i 0x50000000, i 18, i 36, i 430, i 32, p R0, i 0, i 0, i 0) p.R4'
  SetCtlColors $R4 0xF6F3F4 0x120E12
FunctionEnd

Function ZallaFinishShow
  FindWindow $R0 "#32770" "" $HWNDPARENT
  SetCtlColors $R0 0xF6F3F4 0x120E12
  GetDlgItem $R1 $R0 1201
  SetCtlColors $R1 0xFFFFFF 0x120E12
  GetDlgItem $R1 $R0 1202
  SetCtlColors $R1 0xF6F3F4 0x120E12
FunctionEnd

!ifdef BUILD_UNINSTALLER
  Var ZallaDeleteData
  Var ZallaDeleteCheckbox

  Function un.ZallaByeCreate
    nsDialogs::Create 1018
    Pop $0
    SetCtlColors $0 0xF6F3F4 0x120E12
    System::Call 'user32::SetWindowLong(p $0, i -20, i 0)'

    ${NSD_CreateLabel} 18u 16u 86% 14u "ZALLA"
    Pop $1
    SetCtlColors $1 0xE33B4F 0x120E12
    CreateFont $2 "Segoe UI" 11 700
    SendMessage $1 ${WM_SETFONT} $2 0

    ${NSD_CreateLabel} 18u 34u 86% 24u "Before you go"
    Pop $1
    SetCtlColors $1 0xFFFFFF 0x120E12
    CreateFont $2 "Segoe UI" 20 700
    SendMessage $1 ${WM_SETFONT} $2 0

    ${NSD_CreateLabel} 18u 62u 86% 28u "Zalla will be removed, including the Start menu and desktop shortcuts."
    Pop $1
    SetCtlColors $1 0xF6F3F4 0x120E12

    ${NSD_CreateCheckbox} 18u 98u 86% 18u "Also delete bookmarks, history, and other browsing data"
    Pop $ZallaDeleteCheckbox
    ${NSD_SetState} $ZallaDeleteCheckbox ${BST_UNCHECKED}
    SetCtlColors $ZallaDeleteCheckbox 0xF6F3F4 0x120E12

    nsDialogs::Show
  FunctionEnd

  Function un.ZallaByeLeave
    ${NSD_GetState} $ZallaDeleteCheckbox $ZallaDeleteData
  FunctionEnd
!endif

!macro customWelcomePage
  Page custom ZallaWelcomeCreate ZallaWelcomeLeave
!macroend

!macro customUnWelcomePage
  UninstPage custom un.ZallaByeCreate un.ZallaByeLeave
!macroend

!macro customUnInstall
  ${If} $ZallaDeleteData == ${BST_CHECKED}
    RMDir /r "$APPDATA\Zalla"
    RMDir /r "$LOCALAPPDATA\Zalla"
    RMDir /r "$APPDATA\zalla-desktop"
    RMDir /r "$LOCALAPPDATA\zalla-desktop"
  ${EndIf}
!macroend
