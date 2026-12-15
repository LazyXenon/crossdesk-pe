Unicode true
!include "LogicLib.nsh"
!include "x64.nsh"
!include "FileFunc.nsh"
!include "StrFunc.nsh"
${StrStr}
${UnStrStr}

; 安装/升级/卸载前：先停服务，再结束客户端与其子进程。
; 旧逻辑只检测、检测到就中止，所以托盘还挂着时会一直提示“程序在运行”。
!macro CheckClientRunning PREFIX
    ; 1) 通过 SCM 停止服务，给它一点时间退出。
    nsExec::ExecToStack '"$SYSDIR\sc.exe" stop CrossDeskService'
    Pop $0
    Pop $1
    Sleep 1200

    ; 2) 强制结束所有相关进程（taskkill 对不存在的进程返回 128，可忽略）。
    StrCpy $R2 0
    ${Do}
        nsExec::ExecToStack '"$SYSDIR\taskkill.exe" /F /T /IM CrossDesk.exe'
        Pop $0
        Pop $1
        nsExec::ExecToStack '"$SYSDIR\taskkill.exe" /F /T /IM crossdesk_service.exe'
        Pop $0
        Pop $1
        nsExec::ExecToStack '"$SYSDIR\taskkill.exe" /F /T /IM crossdesk_session_helper.exe'
        Pop $0
        Pop $1
        nsExec::ExecToStack '"$SYSDIR\taskkill.exe" /F /T /IM crossdesk_updater.exe'
        Pop $0
        Pop $1
        nsExec::ExecToStack '"$SYSDIR\taskkill.exe" /F /T /IM crossdesk_privacy_window.exe'
        Pop $0
        Pop $1
        nsExec::ExecToStack '"$SYSDIR\taskkill.exe" /F /T /IM crossdesk_privacy_cursor_helper.exe'
        Pop $0
        Pop $1
        Sleep 500

        ; 3) 复查是否真的退出了。
        nsExec::ExecToStack '"$SYSDIR\tasklist.exe" /FI "IMAGENAME eq CrossDesk.exe" /FO CSV /NH'
        Pop $0
        Pop $1
        ${${PREFIX}StrStr} $0 $1 'CrossDesk.exe'
        ${If} $0 == ""
            ${${PREFIX}StrStr} $0 $1 'crossdesk.exe'
        ${EndIf}
        ${If} $0 == ""
            ${ExitDo}
        ${EndIf}

        IntOp $R2 $R2 + 1
        ${If} $R2 >= 8
            !insertmacro Fail "CrossDesk 仍在后台运行，自动结束未成功。请在任务管理器里结束 CrossDesk.exe（以及 crossdesk_service.exe）后重试。" 4
        ${EndIf}
    ${Loop}
!macroend
!define PRODUCT "CrossDesk PE"
!define UNINSTALL "Software\Microsoft\Windows\CurrentVersion\Uninstall\CrossDeskPE"
!define OFFICIAL "Software\Microsoft\Windows\CurrentVersion\Uninstall\CrossDesk"
!define SERVICE "SYSTEM\CurrentControlSet\Services\CrossDeskService"
!define UNLOCK_CLSID "{FBEC31A3-7425-4EB0-9A95-C0F61B79CF3A}"
!define UNLOCK_PROVIDER "Software\Microsoft\Windows\CurrentVersion\Authentication\Credential Providers\${UNLOCK_CLSID}"
!define UNLOCK_COM "Software\Classes\CLSID\${UNLOCK_CLSID}"

Name "${PRODUCT} ${VERSION}"
OutFile "${OUTPUT}"
InstallDir "$PROGRAMFILES64\CrossDesk PE"
RequestExecutionLevel admin
SetCompressor /SOLID lzma

!include "MUI2.nsh"
!include "nsDialogs.nsh"
!define MUI_ABORTWARNING
Var MaintenanceUninstall
Var PurgeCheckbox
Var PurgeLocalData
; 安装位置可选，但服务由 LocalSystem 运行，因此拒绝普通用户可写的目录。
!insertmacro MUI_PAGE_DIRECTORY
; Fresh installations skip maintenance; /S retains unattended repair.
Page custom MaintenancePage MaintenanceLeave
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_UNPAGE_CONFIRM
UninstPage custom un.DataPage un.LeaveDataPage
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

Function un.DataPage
    !insertmacro MUI_HEADER_TEXT "卸载 CrossDesk PE" "默认保留本地数据，供重新安装时使用。"
    nsDialogs::Create 1018
    Pop $0
    ${If} $0 == error
        Abort
    ${EndIf}
    ${NSD_CreateCheckbox} 0 4u 100% 14u "同时删除 CrossDesk PE 本地数据"
    Pop $PurgeCheckbox
    ${NSD_CreateLabel} 12u 23u 94% 42u "删除本机设备 ID、保存的密码、可信设备、当前用户的设置和连接记录，以及应用和服务日志。删除后无法恢复。"
    Pop $0
    nsDialogs::Show
FunctionEnd

Function un.LeaveDataPage
    ${NSD_GetState} $PurgeCheckbox $PurgeLocalData
FunctionEnd

; 安装时顺带准备驱动；失败不阻断主程序安装（与上游行为一致）。
!macro PreparePeDriver NAME ARG
    DetailPrint "正在准备 ${NAME}"
    ClearErrors
    ExecWait '"$INSTDIR\CrossDesk.exe" ${ARG}' $R3
    ${If} ${Errors}
        StrCpy $R3 1603
    ${EndIf}
    ${If} $R3 == 0
        DetailPrint "${NAME} 已就绪。"
    ${ElseIf} $R3 == 3010
        DetailPrint "${NAME} 已安装，需重启完成设备初始化。"
    ${ElseIf} $R3 == 3017
        DetailPrint "${NAME} 旧驱动仍在卸载，本次跳过。"
    ${ElseIf} $R3 == 740
        DetailPrint "${NAME} 需要管理员权限，已跳过。"
    ${Else}
        DetailPrint "${NAME} 准备返回 $R3（不影响主程序安装）。"
    ${EndIf}
!macroend

Function .onInit
    ${IfNot} ${RunningX64}
        !insertmacro Fail "此安装包仅用于 64 位 Windows。" 1
    ${EndIf}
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
    ; 已装过就把上次选的位置作为默认值；命令行 /D= 指定的位置优先。
    System::Call 'kernel32::GetCommandLineW() w .r1'
    ClearErrors
    ${GetOptions} $1 "/D=" $2
    ${If} ${Errors}
        ReadRegStr $0 HKLM "${UNINSTALL}" "InstallLocation"
        ${If} $0 != ""
            StrCpy $INSTDIR $0
        ${EndIf}
    ${EndIf}
FunctionEnd

; 点「安装」时校验位置：必须绝对路径、不能是盘根、不能是目录链接，
; 也不能落在普通用户可写的目录（服务以 LocalSystem 运行，避免被替换利用）。
Function .onVerifyInstDir
    ${If} $INSTDIR == ""
        Abort
    ${EndIf}
    ; 必须是 X:\ 开头的本地路径
    StrCpy $3 $INSTDIR 2
    StrCpy $4 $INSTDIR 1
    ${If} $4 == "\"
        MessageBox MB_ICONSTOP "请选择带盘符的本机目录，例如 D:\Apps\CrossDesk PE。" /SD IDOK
        Abort
    ${EndIf}
    ${If} $3 == ""
        Abort
    ${EndIf}
    ; 拒绝根目录
    StrCpy $5 $INSTDIR "" -1
    StrCpy $6 $INSTDIR 3
    ${If} $6 == "$3\"
    ${AndIf} $5 == "\"
        MessageBox MB_ICONSTOP "不能装到磁盘根目录，请另建子文件夹。" /SD IDOK
        Abort
    ${EndIf}
    ; 拒绝用户目录、桌面、临时目录（服务以 LocalSystem 运行，不能从普通用户可改的位置加载程序）
    StrLen $9 $PROFILE
    StrCpy $R0 $INSTDIR $9
    StrCmp $R0 $PROFILE unsafe_dir
    StrLen $9 $DESKTOP
    StrCpy $R0 $INSTDIR $9
    StrCmp $R0 $DESKTOP unsafe_dir
    StrLen $9 $TEMP
    StrCpy $R0 $INSTDIR $9
    StrCmp $R0 $TEMP unsafe_dir
    StrLen $9 $DOCUMENTS
    StrCpy $R0 $INSTDIR $9
    StrCmp $R0 $DOCUMENTS unsafe_dir
    Goto dir_checked

    unsafe_dir:
    MessageBox MB_ICONSTOP "该目录在用户目录/桌面/临时目录下，服务会从可被普通用户替换的位置加载程序。请改用 C:\Program Files 或 D:\Apps 这类受保护目录。" /SD IDOK
    Abort

    dir_checked:
    System::Call 'kernel32::GetFileAttributesW(w "$INSTDIR") i.r0'
    ${If} $0 != -1
        IntOp $1 $0 & 0x400
        ${If} $1 != 0
            MessageBox MB_ICONSTOP "所选目录是目录链接，请另选一个普通文件夹。" /SD IDOK
            Abort
        ${EndIf}
        ReadRegStr $2 HKLM "${UNINSTALL}" "InstallLocation"
        ${If} $2 != $INSTDIR
            ; 允许选用空目录，避免挡住正常的自定义位置
            FindFirst $1 $2 "$INSTDIR\*.*"
            loop_dir:
                StrCmp $2 "" dir_empty
                StrCmp $2 "." next_dir
                StrCmp $2 ".." next_dir
                FindClose $1
                MessageBox MB_ICONSTOP "该目录已有其他文件且不属于 CrossDesk PE，请另选目录。" /SD IDOK
                Abort
            next_dir:
                FindNext $1 $2
                Goto loop_dir
            dir_empty:
                FindClose $1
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
    ; $INSTDIR 由目录页决定（默认上次安装的位置，可改成新位置）。
    Call .onVerifyInstDir
    ; 记住旧位置，装好新版后把旧目录清掉，避免同一个程序留两份。
    ReadRegStr $8 HKLM "${UNINSTALL}" "InstallLocation"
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
    ; VB-CABLE 虚拟声卡驱动包：应用在“接收远端麦克风”时读同目录的这个 zip
    File "${PAYLOAD}\VBCABLE_Driver_Pack46.zip"
    File "${LICENSE_FILE}"
    ${If} ${Errors}
        !insertmacro Fail "程序文件未写完整。请关闭旧程序并检查磁盘空间。" 6
    ${EndIf}
    ; 清理旧版遗留的最高权限自启计划任务（PE 已改为普通 HKCU Run 项）
    nsExec::ExecToStack '"$SYSDIR\schtasks.exe" /Query /TN "CrossDesk Autostart*" /FO CSV /NH'
    Pop $R4
    Pop $R5
    ${If} $R4 == 0
        nsExec::ExecToStack '"$SYSDIR\schtasks.exe" /Delete /TN "CrossDesk Autostart*" /F'
        Pop $R4
        Pop $R5
        DetailPrint "已清理旧版高权限自启任务。"
    ${EndIf}    ; 连接时解锁：LogonUI 需要从系统目录加载该凭据提供程序，必须注册 64 位 CLSID。
    SetRegView 64
    ${DisableX64FSRedirection}
    SetOutPath "$SYSDIR"
    File "${PAYLOAD}\crossdesk_unlock.dll"
    SetOutPath "$INSTDIR"
    WriteRegStr HKLM "${UNLOCK_COM}\InprocServer32" "" "$SYSDIR\crossdesk_unlock.dll"
    WriteRegStr HKLM "${UNLOCK_COM}\InprocServer32" "ThreadingModel" "Apartment"
    WriteRegStr HKLM "${UNLOCK_PROVIDER}" "" "CrossDesk"
    ${EnableX64FSRedirection}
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
    ; 先装驱动：安装器已是管理员，CLI 会静默装好 VB-CABLE 与虚拟显示驱动。
    !insertmacro PreparePeDriver "Amyuni 虚拟显示" "--install-display-driver"
    !insertmacro PreparePeDriver "VB-CABLE 虚拟声卡" "--install-audio-driver"
    CreateShortCut "$DESKTOP\CrossDesk PE.lnk" "$INSTDIR\CrossDesk.exe"
    CreateShortCut "$SMPROGRAMS\CrossDesk PE.lnk" "$INSTDIR\CrossDesk.exe"
    ; 换了安装位置：新版已经就绪、服务也指向新目录，这时再清旧目录。
    ${If} $8 != ""
    ${AndIf} $8 != $INSTDIR
        Delete "$8\CrossDesk.exe"
        Delete "$8\crossdesk_service.exe"
        Delete "$8\crossdesk_session_helper.exe"
        Delete "$8\crossdesk_privacy_cursor_helper.exe"
        Delete "$8\crossdesk_privacy_window.dll"
        Delete "$8\slint_cpp.dll"
        Delete "$8\wgc_plugin.dll"
        Delete "$8\LICENSE"
        Delete "$8\卸载.exe"
        RMDir /r "$8\usbmmidd_v2"
        Delete "$8\VBCABLE_Driver_Pack46.zip"
        RMDir "$8"
    ${EndIf}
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
    ${If} $INSTDIR == ""
        !insertmacro Fail "没有找到属于 CrossDesk PE 的安装记录。" 9
    ${EndIf}
    ; 安装位置可以是用户自选目录，只校验它是本机绝对路径、存在且不是目录链接。
    StrCpy $4 $INSTDIR 1
    ${If} $4 == "\"
        !insertmacro Fail "安装记录指向了无效路径，已停止卸载。" 9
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

    ; 注销连接时解锁的凭据提供程序
    SetRegView 64
    ${DisableX64FSRedirection}
    DeleteRegKey HKLM "${UNLOCK_PROVIDER}"
    DeleteRegKey HKLM "${UNLOCK_COM}"
    Delete /REBOOTOK "$SYSDIR\crossdesk_unlock.dll"
    ${EnableX64FSRedirection}
    ; 无论是否勾选，都删掉本次安装留下的自启 Run 项和旧版高权限任务。
    DeleteRegValue HKCU "Software\Microsoft\Windows\CurrentVersion\Run" "CrossDesk"
    nsExec::ExecToStack '"$SYSDIR\schtasks.exe" /Delete /TN "CrossDesk Autostart*" /F'
    Pop $R4
    Pop $R5
    ; 勾选时彻底清除本地数据（CLI 由应用自身实现，含设备 ID/密码/记录/日志）
    ${If} $PurgeLocalData == ${BST_CHECKED}
        ClearErrors
        ExecWait '"$INSTDIR\CrossDesk.exe" --purge-local-data' $0
        ${If} ${Errors}
        ${OrIf} $0 != 0
            MessageBox MB_ICONSTOP|MB_OK "未能清除全部 CrossDesk PE 数据。请关闭占用这些文件的程序，然后重新运行卸载。" /SD IDOK
            SetErrorLevel 1
            Quit
        ${EndIf}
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
    Delete "$INSTDIR\VBCABLE_Driver_Pack46.zip"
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
    ${If} $PurgeLocalData == ${BST_CHECKED}
        DeleteRegKey HKCU "Software\CrossDesk"
        DeleteRegKey HKLM "Software\CrossDesk"
    ${EndIf}
FunctionEnd
