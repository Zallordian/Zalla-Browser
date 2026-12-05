!include "nsDialogs.nsh"
!include "LogicLib.nsh"

; Dark Zalla pages. These defines are read when the installer pages are built.
!define MUI_BGCOLOR "1C1216"
!define MUI_TEXTCOLOR "F6F3F4"
!define MUI_HEADER_BGCOLOR "E33B4F"
!define MUI_HEADER_TEXTCOLOR "FFFFFF"
!define MUI_BRANDINGTEXT "Zalla"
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

Var ZallaWelcomeDialog

Function ZallaWelcomeCreate
  nsDialogs::Create 1018
  Pop $ZallaWelcomeDialog
  SetCtlColors $ZallaWelcomeDialog 0xF6F3F4 0x1C1216

  ${NSD_CreateLabel} 0 8u 100% 12u "ZALLA"
  Pop $0
  SetCtlColors $0 0xE33B4F 0x1C1216
  CreateFont $1 "Segoe UI" 11 700
  SendMessage $0 ${WM_SETFONT} $1 0

  ${NSD_CreateLabel} 0 24u 100% 18u "Welcome to Zalla"
  Pop $0
  SetCtlColors $0 0xF6F3F4 0x1C1216
  CreateFont $1 "Segoe UI" 22 700
  SendMessage $0 ${WM_SETFONT} $1 0

  ${NSD_CreateLabel} 0 48u 100% 36u "Private by default. Beautiful by design.$\r$\nThis installs Zalla just for you, and adds a Start menu shortcut and a desktop shortcut."
  Pop $0
  SetCtlColors $0 0xF6F3F4 0x1C1216

  nsDialogs::Show
FunctionEnd

Function ZallaWelcomeLeave
FunctionEnd

!ifdef BUILD_UNINSTALLER
  Var ZallaDeleteData
  Var ZallaDeleteCheckbox

  Function un.ZallaByeCreate
    nsDialogs::Create 1018
    Pop $0
    SetCtlColors $0 0xF6F3F4 0x1C1216

    ${NSD_CreateLabel} 0 8u 100% 12u "ZALLA"
    Pop $1
    SetCtlColors $1 0xE33B4F 0x1C1216

    ${NSD_CreateLabel} 0 24u 100% 16u "Before you go"
    Pop $1
    SetCtlColors $1 0xF6F3F4 0x1C1216
    CreateFont $2 "Segoe UI" 20 700
    SendMessage $1 ${WM_SETFONT} $2 0

    ${NSD_CreateLabel} 0 46u 100% 24u "Zalla will be removed, including the Start menu and desktop shortcuts."
    Pop $1
    SetCtlColors $1 0xF6F3F4 0x1C1216

    ${NSD_CreateCheckbox} 0 76u 100% 18u "Also delete bookmarks, history, and other browsing data"
    Pop $ZallaDeleteCheckbox
    ${NSD_SetState} $ZallaDeleteCheckbox ${BST_UNCHECKED}

    nsDialogs::Show
  FunctionEnd

  Function un.ZallaByeLeave
    ${NSD_GetState} $ZallaDeleteCheckbox $ZallaDeleteData
  FunctionEnd
!endif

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
