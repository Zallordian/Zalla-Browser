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
  !define MUI_PAGE_CUSTOMFUNCTION_LEAVE ZallaInstLeave
!macroend

!macro customFinishPage
  Function ZallaStartApp
    ${if} ${isUpdated}
      StrCpy $1 "--updated"
    ${else}
      StrCpy $1 ""
    ${endif}
    ${StdUtils.ExecShellAsUser} $0 "$launchLink" "open" "$1"
  FunctionEnd

  !define MUI_FINISHPAGE_RUN
  !define MUI_FINISHPAGE_RUN_FUNCTION ZallaStartApp
  !define MUI_PAGE_CUSTOMFUNCTION_SHOW ZallaFinishShow
  !insertmacro MUI_PAGE_FINISH
!macroend

Var ZallaWelcomeDialog
Var ZallaProgress
Var ZallaStatus
Var ZallaTip
Var ZallaTipIndex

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
  GetDlgItem $0 $HWNDPARENT 1039
  ShowWindow $0 ${SW_HIDE}
  GetDlgItem $0 $HWNDPARENT 1045
  ShowWindow $0 ${SW_HIDE}
  ${NSD_CreateTimer} un.ZallaPaint 250
FunctionEnd

Function un.ZallaPaint
  FindWindow $0 "#32770" "" $HWNDPARENT
  ${If} $0 = 0
    Return
  ${EndIf}
  SetCtlColors $0 0xF6F3F4 0x120E12
  GetDlgItem $1 $0 1004
  ${If} $1 <> 0
    System::Call 'uxtheme::SetWindowTheme(i r1, w " ", w " ")'
    SendMessage $1 0x409 0 0x4F3BE3
    SendMessage $1 0x401 0 0x2A2428
  ${EndIf}
  GetDlgItem $1 $0 1027
  ${If} $1 <> 0
    SetCtlColors $1 0xF6F3F4 0x120E12
  ${EndIf}
  GetDlgItem $1 $0 1201
  ${If} $1 <> 0
    SetCtlColors $1 0xFFFFFF 0x120E12
  ${EndIf}
  GetDlgItem $1 $0 1202
  ${If} $1 <> 0
    SetCtlColors $1 0xF6F3F4 0x120E12
  ${EndIf}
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

  ${NSD_CreateLabel} 18u 78u 86% 48u "Private by default. Beautiful by design.$\r$\n$\r$\nThis installs Zalla just for you, with a Start menu shortcut and a desktop shortcut."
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
  GetDlgItem $ZallaProgress $R0 1004
  System::Call 'uxtheme::SetWindowTheme(i $ZallaProgress, w " ", w " ")'
  SendMessage $ZallaProgress 0x409 0 0x4F3BE3
  SendMessage $ZallaProgress 0x401 0 0x2A2428
  GetDlgItem $ZallaStatus $R0 1027
  SendMessage $ZallaStatus ${WM_SETTEXT} 0 "STR:Copying files 0%"
  SetCtlColors $ZallaStatus 0xF6F3F4 0x120E12
  GetDlgItem $R3 $R0 1006
  ShowWindow $R3 ${SW_HIDE}
  ${If} $ZallaTip == 0
    System::Call 'user32::CreateWindowEx(i 0, w "STATIC", w "Tip: Brave Search is ready when you are. You can switch engines later.", i 0x50000080, i 18, i 110, i 430, i 48, p r0, i 0, i 0, i 0) p.R4'
    StrCpy $ZallaTip $R4
    SetCtlColors $ZallaTip 0xF6F3F4 0x120E12
    CreateFont $1 "Segoe UI" 10 400
    SendMessage $ZallaTip ${WM_SETFONT} $1 0
  ${EndIf}
  StrCpy $ZallaTipIndex 0
  ${NSD_CreateTimer} ZallaInstTick 400
FunctionEnd

Function ZallaInstLeave
  ${NSD_KillTimer} ZallaInstTick
FunctionEnd

Function ZallaInstTick
  ${If} $ZallaProgress = 0
    Return
  ${EndIf}
  SendMessage $ZallaProgress 0x408 0 0 $0
  SendMessage $ZallaProgress 0x407 0 0 $1
  ${If} $1 <= 0
    StrCpy $2 0
  ${Else}
    IntOp $3 $1 / 100
    ${If} $3 < 1
      StrCpy $3 1
    ${EndIf}
    IntOp $2 $0 / $3
    ${If} $2 > 100
      StrCpy $2 100
    ${EndIf}
  ${EndIf}
  SendMessage $ZallaStatus ${WM_SETTEXT} 0 "STR:Copying files $2%"
  IntOp $ZallaTipIndex $ZallaTipIndex + 1
  IntOp $3 $ZallaTipIndex % 10
  ${If} $3 != 0
    Return
  ${EndIf}
  IntOp $3 $ZallaTipIndex / 10
  IntOp $3 $3 % 4
  ${If} $3 == 0
    SendMessage $ZallaTip ${WM_SETTEXT} 0 "STR:Tip: Brave Search is ready when you are. You can switch engines later."
  ${ElseIf} $3 == 1
    SendMessage $ZallaTip ${WM_SETTEXT} 0 "STR:Tip: Ads and trackers are blocked while you browse."
  ${ElseIf} $3 == 2
    SendMessage $ZallaTip ${WM_SETTEXT} 0 "STR:Tip: Bookmarks and history stay on this PC."
  ${Else}
    SendMessage $ZallaTip ${WM_SETTEXT} 0 "STR:Tip: A password manager keeps your logins safer than the browser can."
  ${EndIf}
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

    ${NSD_CreateLabel} 18u 64u 86% 32u "Zalla will be removed, including the Start menu and desktop shortcuts."
    Pop $1
    SetCtlColors $1 0xF6F3F4 0x120E12

    ${NSD_CreateCheckbox} 18u 104u 86% 18u "Also delete bookmarks, history, and other browsing data"
    Pop $ZallaDeleteCheckbox
    ${NSD_SetState} $ZallaDeleteCheckbox ${BST_UNCHECKED}
    SetCtlColors $ZallaDeleteCheckbox 0xF6F3F4 0x120E12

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
