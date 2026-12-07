Unicode true
!include "LogicLib.nsh"
!include "x64.nsh"
!include "FileFunc.nsh"
!include "StrFunc.nsh"
${StrStr}
${UnStrStr}

!macro CheckClientRunning PREFIX
    nsExec::ExecToStack '"$SYSDIR\tasklist.exe" /FI "IMAGENAME eq CrossDesk.exe" /FO CSV /NH'
    Pop $0
    Pop $1
    ${If} $0 != 0
        !insertmacro Fail "未能确认旧客户端是否已退出，请重试。" 4
    ${EndIf}
    ${${PREFIX}StrStr} $0 $1 '"crossdesk.exe"'
    ${If} $0 == ""
        ${${PREFIX}StrStr} $0 $1 '"CrossDesk.exe"'
    ${EndIf}
    ${If} $0 != ""
        !insertmacro Fail "请先从系统托盘退出正在运行的 CrossDesk，再重试。" 4
    ${EndIf}
!macroend
!define PRODUCT "CrossDesk PE"
!define UNINSTALL "Software\Microsoft\Windows\CurrentVersion\Uninstall\CrossDeskPE"
!define OFFICIAL "Software\Microsoft\Windows\CurrentVersion\Uninstall\CrossDesk"
!define SERVICE "SYSTEM\CurrentControlSet\Services\CrossDeskService"

Name "${PRODUCT} ${VERSION}"
OutFile "${OUTPUT}"
InstallDir "$PROGRAMFILES64\CrossDesk PE"
RequestExecutionLevel admin
SetCompressor /SOLID lzma

!include "MUI2.nsh"
!include "nsDialogs.nsh"
!define MUI_ABORTWARNING
Var MaintenanceUninstall
; Fresh installations skip maintenance; /S retains unattended repair.
Page custom MaintenancePage MaintenanceLeave
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "SimpChinese"

VIProductVersion "${NUMERIC}"
VIAddVersionKey "ProductName" "CrossDesk PE"
VIAddVersionKey "ProductVersion" "${VERSION}"
VIAddVersionKey "FileVersion" "${VERSION}"
VIAddVersionKey "FileDescription" "CrossDesk PE 安装程序"
VIAddVersionKey "LegalCopyright" "CrossDesk contributors; local build by CrossDesk PE contributors"

!macro Fail TEXT CODE
    MessageBox MB_ICONSTOP|MB_OK "${TEXT}" /SD IDOK
    SetErrorLevel ${CODE}
    Quit
!macroend

Function .onInit
    ${IfNot} ${RunningX64}
        !insertmacro Fail "此安装包仅用于 64 位 Windows。" 1
    ${EndIf}
    ; A LocalSystem service must not load binaries from writable folders.
    StrCpy $INSTDIR "$PROGRAMFILES64\CrossDesk PE"
    SetShellVarContext all
    SetRegView 32
    ReadRegStr $0 HKLM "${OFFICIAL}" "UninstallString"
    ${If} $0 != ""
        !insertmacro Fail "检测到正式版 CrossDesk。此安装包不会覆盖它。请先备份数据并通过 Windows 设置卸载旧正式版。" 2
    ${EndIf}
    SetRegView 64
    ReadRegStr $0 HKLM "${OFFICIAL}" "UninstallString"
    ${If} $0 != ""
        !insertmacro Fail "检测到正式版 CrossDesk。此安装包不会覆盖它。请先备份数据并通过 Windows 设置卸载旧正式版。" 2
    ${EndIf}
    ; Do not reuse paths from older builds that allowed arbitrary directories.
FunctionEnd

; 目录页点「安装」时校验：不允许装进别人的目录或目录链接。
Function .onVerifyInstDir
    System::Call 'kernel32::GetFileAttributesW(w "$INSTDIR") i.r0'
    ${If} $0 != -1
        IntOp $1 $0 & 0x400
        ${If} $1 != 0
            MessageBox MB_ICONSTOP "所选目录是目录链接，请另选一个普通文件夹。" /SD IDOK
            Abort
        ${EndIf}
        ReadRegStr $2 HKLM "${UNINSTALL}" "InstallLocation"
        ${If} $2 != $INSTDIR
            MessageBox MB_ICONSTOP "该目录已存在且不属于 CrossDesk PE，请另选目录。" /SD IDOK
            Abort
        ${EndIf}
    ${EndIf}
FunctionEnd

Function MaintenancePage
    ReadRegStr $0 HKLM "${UNINSTALL}" "InstallLocation"
    ${If} $0 != $INSTDIR
        Abort
    ${EndIf}
    !insertmacro MUI_HEADER_TEXT "维护 CrossDesk PE" "请选择修复现有安装或卸载。"
    nsDialogs::Create 1018
    Pop $0
    ${If} $0 == error
        !insertmacro Fail "未能打开维护页面。" 11
    ${EndIf}
    ${NSD_CreateRadioButton} 0 8u 100% 14u "修复安装（重新部署程序和服务，保留个人设置）"
    Pop $0
    ${NSD_Check} $0
    ${NSD_CreateRadioButton} 0 32u 100% 14u "卸载 CrossDesk PE"
    Pop $MaintenanceUninstall
    ${NSD_CreateLabel} 0 60u 100% 20u "请先从系统托盘退出 CrossDesk，再点下一步。"
    Pop $0
    nsDialogs::Show
FunctionEnd

Function MaintenanceLeave
    ${NSD_GetState} $MaintenanceUninstall $0
    ${If} $0 != ${BST_CHECKED}
        Return
    ${EndIf}
    Call .onVerifyInstDir
    !insertmacro CheckClientRunning ""
    IfFileExists "$INSTDIR\CrossDesk.exe" maintenance_remove
    MessageBox MB_ICONSTOP|MB_OK "程序文件已缺失，请先修复安装，再卸载。"
    Abort

    maintenance_remove:
    ; Use this package's cleanup even when upgrading from an older uninstaller.
    ClearErrors
    WriteUninstaller "$INSTDIR\卸载.exe"
    ${If} ${Errors}
        !insertmacro Fail "未能更新卸载程序，请重试。" 11
    ${EndIf}
    Exec '"$INSTDIR\卸载.exe"'
    ${If} ${Errors}
        !insertmacro Fail "未能启动卸载程序，请重试。" 11
    ${EndIf}
    Quit
FunctionEnd

Section
    StrCpy $INSTDIR "$PROGRAMFILES64\CrossDesk PE"
    Call .onVerifyInstDir
    !insertmacro CheckClientRunning ""
    ReadRegStr $0 HKLM "${SERVICE}" "ImagePath"
    ${If} $0 != ""
        ; Stop via SCM, never execute a binary from the old writable location.
        nsExec::ExecToStack '"$SYSDIR\sc.exe" stop CrossDeskService'
        Pop $1
        Pop $2
        ${If} $1 != 0
        ${AndIf} $1 != 1062
            !insertmacro Fail "旧 CrossDesk 服务未能停止。请退出旧版再试，或重启后重新安装。" 5
        ${EndIf}
    ${EndIf}
    SetOutPath "$INSTDIR"
    SetOverwrite on
    ClearErrors
    File /oname=CrossDesk.exe "${PAYLOAD}\crossdesk.exe"
    File "${PAYLOAD}\crossdesk_service.exe"
    File "${PAYLOAD}\crossdesk_session_helper.exe"
    File "${PAYLOAD}\crossdesk_privacy_cursor_helper.exe"
    File "${PAYLOAD}\crossdesk_privacy_window.dll"
    File "${PAYLOAD}\slint_cpp.dll"
    File "${PAYLOAD}\wgc_plugin.dll"
    File /r "${PAYLOAD}\usbmmidd_v2"
    File "${LICENSE_FILE}"
    ${If} ${Errors}
        !insertmacro Fail "程序文件未写完整。请关闭旧程序并检查磁盘空间。" 6
    ${EndIf}
    ; Write ownership and uninstall information before starting the service so a
    ; failed registration can be repaired by running the same installer again.
    WriteUninstaller "$INSTDIR\卸载.exe"
    WriteRegStr HKLM "${UNINSTALL}" "DisplayName" "${PRODUCT}"
    WriteRegStr HKLM "${UNINSTALL}" "DisplayVersion" "${VERSION}"
    WriteRegStr HKLM "${UNINSTALL}" "Publisher" "CrossDesk PE contributors"
    WriteRegStr HKLM "${UNINSTALL}" "UninstallString" '$\"$INSTDIR\卸载.exe$\"'
    WriteRegStr HKLM "${UNINSTALL}" "InstallLocation" "$INSTDIR"
    WriteRegStr HKLM "${UNINSTALL}" "DisplayIcon" "$INSTDIR\CrossDesk.exe"
    ${If} ${Errors}
        !insertmacro Fail "写入卸载信息失败。" 7
    ${EndIf}
    ClearErrors
    ExecWait '"$INSTDIR\CrossDesk.exe" --service-repair' $0
    ${If} ${Errors}
    ${OrIf} $0 != 0
        !insertmacro Fail "Windows 服务未完成注册或启动。请重试安装；如仍失败，请查看 CrossDesk 日志。" 8
    ${EndIf}
    CreateShortCut "$DESKTOP\CrossDesk PE.lnk" "$INSTDIR\CrossDesk.exe"
    CreateShortCut "$SMPROGRAMS\CrossDesk PE.lnk" "$INSTDIR\CrossDesk.exe"
    ; Ask the interactive Explorer to open the installed app, not an elevated
    ; child process of the installer. This uses the signed-in user's profile.
    ${GetParameters} $0
    ClearErrors
    ${GetOptions} $0 "/NO-LAUNCH" $1
    IfErrors 0 done
    Exec '"$WINDIR\explorer.exe" "$INSTDIR\CrossDesk.exe"'
    done:
SectionEnd

Section "Uninstall"
    SetShellVarContext all
    SetRegView 64
    ReadRegStr $INSTDIR HKLM "${UNINSTALL}" "InstallLocation"
    ${If} $INSTDIR != "$PROGRAMFILES64\CrossDesk PE"
        !insertmacro Fail "没有找到位于标准目录的 CrossDesk PE 安装。" 9
    ${EndIf}
    System::Call 'kernel32::GetFileAttributesW(w "$INSTDIR") i.r0'
    IntOp $1 $0 & 0x400
    ${If} $0 == -1
    ${OrIf} $1 != 0
        !insertmacro Fail "安装目录不存在或为目录链接，已停止卸载。" 9
    ${EndIf}
    IfFileExists "$INSTDIR\CrossDesk.exe" uninstall_found
    !insertmacro Fail "安装目录已不存在：$INSTDIR" 9
    uninstall_found:
    !insertmacro CheckClientRunning "Un"
    ; The service name and startup settings are shared with upstream CrossDesk.
    StrCpy $5 0
    ; The CLI matches autostart entries by executable path, even if the
    ; service was already removed. Re-read ImagePath before service cleanup.
    ClearErrors
    ExecWait '"$INSTDIR\CrossDesk.exe" --autostart-uninstall' $1
    ${If} ${Errors}
    ${OrIf} $1 != 0
        !insertmacro Fail "未能移除本安装的开机启动记录；请重试卸载。" 10
    ${EndIf}
    ReadRegStr $0 HKLM "${SERVICE}" "ImagePath"
    ${If} $0 == '"$INSTDIR\crossdesk_service.exe" --service'
        ClearErrors
        ExecWait '"$INSTDIR\CrossDesk.exe" --service-stop' $1
        ${If} ${Errors}
        ${OrIf} $1 != 0
            !insertmacro Fail "未能停止 CrossDesk PE 服务；应用文件已保留。" 5
        ${EndIf}
        ClearErrors
        ExecWait '"$INSTDIR\CrossDesk.exe" --service-uninstall' $1
        ${If} ${Errors}
        ${OrIf} $1 != 0
            !insertmacro Fail "未能卸载 CrossDesk PE 服务；应用文件已保留。" 8
        ${EndIf}
        StrCpy $5 1
    ${EndIf}

    Call un.CleanRegistry
    Delete "$DESKTOP\CrossDesk PE.lnk"
    Delete "$SMPROGRAMS\CrossDesk PE.lnk"
    Delete "$INSTDIR\CrossDesk.exe"
    Delete "$INSTDIR\crossdesk_service.exe"
    Delete "$INSTDIR\crossdesk_session_helper.exe"
    Delete "$INSTDIR\crossdesk_privacy_cursor_helper.exe"
    Delete "$INSTDIR\crossdesk_privacy_window.dll"
    Delete "$INSTDIR\slint_cpp.dll"
    Delete "$INSTDIR\wgc_plugin.dll"
    Delete "$INSTDIR\LICENSE"
    RMDir /r "$INSTDIR\usbmmidd_v2"
    Delete "$INSTDIR\卸载.exe"
    SetOutPath "$TEMP"
    RMDir "$INSTDIR"
    DeleteRegKey HKLM "${UNINSTALL}"
SectionEnd

Function un.CleanRegistry
    ; Only remove legacy per-user install paths that point to this copy.
    SetRegView 32
    ReadRegStr $0 HKCU "Software\CrossDesk" "InstallDir"
    ${If} $0 == $INSTDIR
        DeleteRegValue HKCU "Software\CrossDesk" "InstallDir"
    ${EndIf}
    DeleteRegKey /ifempty HKCU "Software\CrossDesk"
    SetRegView 64
    ReadRegStr $0 HKCU "Software\CrossDesk" "InstallDir"
    ${If} $0 == $INSTDIR
        DeleteRegValue HKCU "Software\CrossDesk" "InstallDir"
    ${EndIf}
    ; Do not clear shared settings when the service belongs to another copy.
    ${If} $5 = 1
        ReadRegStr $0 HKLM "${OFFICIAL}" "UninstallString"
        SetRegView 32
        ReadRegStr $1 HKLM "${OFFICIAL}" "UninstallString"
        SetRegView 64
        ${If} $0 == ""
        ${AndIf} $1 == ""
            DeleteRegValue HKLM "Software\CrossDesk\Unattended" "Enabled"
            DeleteRegValue HKLM "Software\CrossDesk\Unattended" "SharedIdentityVersion"
            DeleteRegKey /ifempty HKLM "Software\CrossDesk\Unattended"
            DeleteRegValue HKLM "Software\CrossDesk" "LastAttachedDisplayModeV2"
            DeleteRegValue HKCU "Software\CrossDesk" "LastAttachedDisplayModeV2"
            ; Preserve the virtual display driver ownership marker and unknown values.
            DeleteRegKey /ifempty HKLM "Software\CrossDesk"
        ${EndIf}
    ${EndIf}
    DeleteRegKey /ifempty HKCU "Software\CrossDesk"
FunctionEnd
