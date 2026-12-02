# Privacy: telemetry, consumer content, AI, activity, error reporting.
# Every entry cites the win-config doc it comes from (Source). Hives: SOFTWARE, SYSTEM (CurrentControlSet ->
# ControlSet001), NTUSER (= Default user, inherited by every new account), DEFAULT.
@{
Registry = @(
    # --- Diagnostic data (privacy/disable-general-telemetry.md) -----------------------------------
    # Note from the doc: AllowTelemetry=0 is only honoured on Enterprise/Education. On Pro it acts as 1 (Required).
    @{ Id='tel.allow';            Hive='SOFTWARE'; Key='Policies\Microsoft\Windows\DataCollection'; Name='AllowTelemetry'; Type='DWord'; Data=0; Source='privacy/disable-general-telemetry.md' }
    @{ Id='tel.allow.local';      Hive='SOFTWARE'; Key='Microsoft\Windows\CurrentVersion\Policies\DataCollection'; Name='AllowTelemetry'; Type='DWord'; Data=0; Source='privacy/disable-general-telemetry.md' }
    @{ Id='tel.maxallowed';       Hive='SOFTWARE'; Key='Microsoft\Windows\CurrentVersion\Policies\DataCollection'; Name='MaxTelemetryAllowed'; Type='DWord'; Data=1; Source='privacy/disable-general-telemetry.md' }
    @{ Id='tel.devicename';       Hive='SOFTWARE'; Key='Policies\Microsoft\Windows\DataCollection'; Name='AllowDeviceNameInTelemetry'; Type='DWord'; Data=0; Source='privacy/disable-general-telemetry.md' }
    @{ Id='tel.optinnotify';      Hive='SOFTWARE'; Key='Policies\Microsoft\Windows\DataCollection'; Name='DisableTelemetryOptInChangeNotification'; Type='DWord'; Data=1; Source='privacy/disable-general-telemetry.md' }
    @{ Id='tel.limitdump';        Hive='SOFTWARE'; Key='Policies\Microsoft\Windows\DataCollection'; Name='LimitDumpCollection'; Type='DWord'; Data=1; Source='privacy/disable-general-telemetry.md' }
    @{ Id='tel.limitdiaglog';     Hive='SOFTWARE'; Key='Policies\Microsoft\Windows\DataCollection'; Name='LimitDiagnosticLogCollection'; Type='DWord'; Data=1; Source='privacy/disable-general-telemetry.md' }
    @{ Id='tel.feedbacknotif';    Hive='SOFTWARE'; Key='Policies\Microsoft\Windows\DataCollection'; Name='DoNotShowFeedbackNotifications'; Type='DWord'; Data=1; Source='privacy/disable-general-telemetry.md' }
    @{ Id='tel.onesettings';      Hive='SOFTWARE'; Key='Policies\Microsoft\Windows\DataCollection'; Name='DisableOneSettingsDownloads'; Type='DWord'; Data=1; Source='privacy/disable-onesettings-download.md' }
    @{ Id='tel.inventory';        Hive='SOFTWARE'; Key='Policies\Microsoft\Windows\AppCompat'; Name='DisableInventory'; Type='DWord'; Data=1; Source='privacy/disable-general-telemetry.md' }
    @{ Id='tel.ceip';             Hive='SOFTWARE'; Key='Policies\Microsoft\SQMClient\Windows'; Name='CEIPEnable'; Type='DWord'; Data=0; Source='privacy/disable-general-telemetry.md' }
    @{ Id='tel.advid.policy';     Hive='SOFTWARE'; Key='Policies\Microsoft\Windows\AdvertisingInfo'; Name='DisabledByGroupPolicy'; Type='DWord'; Data=1; Source='privacy/disable-general-telemetry.md' }
    @{ Id='tel.advid.user';       Hive='NTUSER';   Key='Software\Microsoft\Windows\CurrentVersion\AdvertisingInfo'; Name='Enabled'; Type='DWord'; Data=0; Source='privacy/disable-general-telemetry.md' }
    @{ Id='tel.tailored';         Hive='NTUSER';   Key='Software\Microsoft\Windows\CurrentVersion\Privacy'; Name='TailoredExperiencesWithDiagnosticDataEnabled'; Type='DWord'; Data=0; Source='privacy/disable-general-telemetry.md' }
    @{ Id='tel.tailored.policy';  Hive='NTUSER';   Key='Software\Policies\Microsoft\Windows\CloudContent'; Name='DisableTailoredExperiencesWithDiagnosticData'; Type='DWord'; Data=1; Source='privacy/disable-general-telemetry.md' }
    @{ Id='tel.linguistic';       Hive='SOFTWARE'; Key='Microsoft\Windows\CurrentVersion\Policies\TextInput'; Name='AllowLinguisticDataCollection'; Type='DWord'; Data=0; Source='privacy/disable-general-telemetry.md' }
    @{ Id='tel.handwriting';      Hive='SOFTWARE'; Key='Policies\Microsoft\Windows\TabletPC'; Name='PreventHandwritingDataSharing'; Type='DWord'; Data=1; Source='privacy/disable-general-telemetry.md' }
    @{ Id='tel.inputperso';       Hive='SOFTWARE'; Key='Policies\Microsoft\InputPersonalization'; Name='AllowInputPersonalization'; Type='DWord'; Data=0; Source='privacy/disable-general-telemetry.md' }
    @{ Id='tel.ink';              Hive='NTUSER';   Key='Software\Microsoft\InputPersonalization'; Name='RestrictImplicitInkCollection'; Type='DWord'; Data=1; Source='privacy/disable-general-telemetry.md' }
    @{ Id='tel.text';             Hive='NTUSER';   Key='Software\Microsoft\InputPersonalization'; Name='RestrictImplicitTextCollection'; Type='DWord'; Data=1; Source='privacy/disable-general-telemetry.md' }
    @{ Id='tel.contacts';         Hive='NTUSER';   Key='Software\Microsoft\InputPersonalization\TrainedDataStore'; Name='HarvestContacts'; Type='DWord'; Data=0; Source='privacy/disable-general-telemetry.md' }
    @{ Id='tel.tipc';             Hive='NTUSER';   Key='Software\Microsoft\Input\TIPC'; Name='Enabled'; Type='DWord'; Data=0; Source='privacy/disable-general-telemetry.md' }
    @{ Id='tel.speech';           Hive='NTUSER';   Key='Software\Microsoft\Speech_OneCore\Settings\OnlineSpeechPrivacy'; Name='HasAccepted'; Type='DWord'; Data=0; Source='privacy/disable-general-telemetry.md' }
    @{ Id='tel.speechmodel';      Hive='SOFTWARE'; Key='Policies\Microsoft\Speech'; Name='AllowSpeechModelUpdate'; Type='DWord'; Data=0; Source='privacy/disable-general-telemetry.md' }
    @{ Id='tel.langlist';         Hive='NTUSER';   Key='Control Panel\International\User Profile'; Name='HttpAcceptLanguageOptOut'; Type='DWord'; Data=1; Source='privacy/disable-general-telemetry.md' }
    @{ Id='tel.siuf';             Hive='NTUSER';   Key='Software\Microsoft\Siuf\Rules'; Name='NumberOfSIUFInPeriod'; Type='DWord'; Data=0; Source='privacy/disable-general-telemetry.md' }
    @{ Id='tel.pwsh';             Hive='SYSTEM';   Key='CurrentControlSet\Control\Session Manager\Environment'; Name='POWERSHELL_TELEMETRY_OPTOUT'; Type='String'; Data='1'; Source='privacy/disable-powershell-net-telemetry.md' }
    @{ Id='tel.dotnet';           Hive='SYSTEM';   Key='CurrentControlSet\Control\Session Manager\Environment'; Name='DOTNET_CLI_TELEMETRY_OPTOUT'; Type='String'; Data='1'; Source='privacy/disable-powershell-net-telemetry.md' }

    # --- Error reporting (privacy/disable-wer.md) --------------------------------------------------
    @{ Id='wer.disable';          Hive='SOFTWARE'; Key='Policies\Microsoft\Windows\Windows Error Reporting'; Name='Disabled'; Type='DWord'; Data=1; Source='privacy/disable-wer.md' }
    @{ Id='wer.autoapprove';      Hive='SOFTWARE'; Key='Policies\Microsoft\Windows\Windows Error Reporting'; Name='AutoApproveOSDumps'; Type='DWord'; Data=0; Source='privacy/disable-wer.md' }

    # --- Consumer content, suggestions, ads (privacy/disable-suggestions-tips-tricks.md) ------------
    @{ Id='cc.consumer';          Hive='SOFTWARE'; Key='Policies\Microsoft\Windows\CloudContent'; Name='DisableWindowsConsumerFeatures'; Type='DWord'; Data=1; Source='privacy/disable-suggestions-tips-tricks.md' }
    @{ Id='cc.cloudoptimized';    Hive='SOFTWARE'; Key='Policies\Microsoft\Windows\CloudContent'; Name='DisableCloudOptimizedContent'; Type='DWord'; Data=1; Source='privacy/disable-suggestions-tips-tricks.md' }
    @{ Id='cc.accountstate';      Hive='SOFTWARE'; Key='Policies\Microsoft\Windows\CloudContent'; Name='DisableConsumerAccountStateContent'; Type='DWord'; Data=1; Source='privacy/disable-suggestions-tips-tricks.md' }
    @{ Id='cc.softlanding';       Hive='SOFTWARE'; Key='Policies\Microsoft\Windows\CloudContent'; Name='DisableSoftLanding'; Type='DWord'; Data=1; Source='privacy/disable-suggestions-tips-tricks.md' }
    @{ Id='cc.spotlight.user';    Hive='NTUSER';   Key='Software\Policies\Microsoft\Windows\CloudContent'; Name='DisableWindowsSpotlightFeatures'; Type='DWord'; Data=1; Source='privacy/disable-suggestions-tips-tricks.md' }
    @{ Id='cc.thirdparty';        Hive='NTUSER';   Key='Software\Policies\Microsoft\Windows\CloudContent'; Name='DisableThirdPartySuggestions'; Type='DWord'; Data=1; Source='privacy/disable-suggestions-tips-tricks.md' }
    @{ Id='cc.pushtoinstall';     Hive='SOFTWARE'; Key='Policies\Microsoft\PushToInstall'; Name='DisablePushToInstall'; Type='DWord'; Data=1; Source='tiny11maker.ps1' }
    @{ Id='cc.cdm.ContentDeliveryAllowed';      Hive='NTUSER'; Key='Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; Name='ContentDeliveryAllowed'; Type='DWord'; Data=0; Source='privacy/disable-suggestions-tips-tricks.md' }
    @{ Id='cc.cdm.FeatureManagementEnabled';    Hive='NTUSER'; Key='Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; Name='FeatureManagementEnabled'; Type='DWord'; Data=0; Source='privacy/disable-suggestions-tips-tricks.md' }
    @{ Id='cc.cdm.OemPreInstalledAppsEnabled';  Hive='NTUSER'; Key='Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; Name='OemPreInstalledAppsEnabled'; Type='DWord'; Data=0; Source='privacy/disable-suggestions-tips-tricks.md' }
    @{ Id='cc.cdm.PreInstalledAppsEnabled';     Hive='NTUSER'; Key='Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; Name='PreInstalledAppsEnabled'; Type='DWord'; Data=0; Source='privacy/disable-suggestions-tips-tricks.md' }
    @{ Id='cc.cdm.PreInstalledAppsEverEnabled'; Hive='NTUSER'; Key='Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; Name='PreInstalledAppsEverEnabled'; Type='DWord'; Data=0; Source='privacy/disable-suggestions-tips-tricks.md' }
    @{ Id='cc.cdm.SilentInstalledAppsEnabled';  Hive='NTUSER'; Key='Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; Name='SilentInstalledAppsEnabled'; Type='DWord'; Data=0; Source='privacy/disable-suggestions-tips-tricks.md' }
    @{ Id='cc.cdm.SoftLandingEnabled';          Hive='NTUSER'; Key='Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; Name='SoftLandingEnabled'; Type='DWord'; Data=0; Source='privacy/disable-suggestions-tips-tricks.md' }
    @{ Id='cc.cdm.SubscribedContentEnabled';    Hive='NTUSER'; Key='Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; Name='SubscribedContentEnabled'; Type='DWord'; Data=0; Source='privacy/disable-suggestions-tips-tricks.md' }
    @{ Id='cc.cdm.SystemPaneSuggestionsEnabled';Hive='NTUSER'; Key='Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; Name='SystemPaneSuggestionsEnabled'; Type='DWord'; Data=0; Source='privacy/disable-suggestions-tips-tricks.md' }
    @{ Id='cc.cdm.RotatingLockScreenEnabled';   Hive='NTUSER'; Key='Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; Name='RotatingLockScreenOverlayEnabled'; Type='DWord'; Data=0; Source='privacy/disable-suggestions-tips-tricks.md' }
    @{ Id='cc.cdm.310093';  Hive='NTUSER'; Key='Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; Name='SubscribedContent-310093Enabled'; Type='DWord'; Data=0; Source='privacy/disable-suggestions-tips-tricks.md' }
    @{ Id='cc.cdm.338387';  Hive='NTUSER'; Key='Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; Name='SubscribedContent-338387Enabled'; Type='DWord'; Data=0; Source='privacy/disable-suggestions-tips-tricks.md' }
    @{ Id='cc.cdm.338388';  Hive='NTUSER'; Key='Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; Name='SubscribedContent-338388Enabled'; Type='DWord'; Data=0; Source='privacy/disable-suggestions-tips-tricks.md' }
    @{ Id='cc.cdm.338389';  Hive='NTUSER'; Key='Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; Name='SubscribedContent-338389Enabled'; Type='DWord'; Data=0; Source='privacy/disable-suggestions-tips-tricks.md' }
    @{ Id='cc.cdm.338393';  Hive='NTUSER'; Key='Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; Name='SubscribedContent-338393Enabled'; Type='DWord'; Data=0; Source='privacy/disable-suggestions-tips-tricks.md' }
    @{ Id='cc.cdm.353694';  Hive='NTUSER'; Key='Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; Name='SubscribedContent-353694Enabled'; Type='DWord'; Data=0; Source='privacy/disable-suggestions-tips-tricks.md' }
    @{ Id='cc.cdm.353696';  Hive='NTUSER'; Key='Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; Name='SubscribedContent-353696Enabled'; Type='DWord'; Data=0; Source='privacy/disable-suggestions-tips-tricks.md' }
    @{ Id='cc.cdm.353698';  Hive='NTUSER'; Key='Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; Name='SubscribedContent-353698Enabled'; Type='DWord'; Data=0; Source='privacy/disable-suggestions-tips-tricks.md' }
    @{ Id='cc.cdm.subscriptions'; Hive='NTUSER'; Key='Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager\Subscriptions'; Delete=$true; Source='tiny11maker.ps1' }
    @{ Id='cc.cdm.suggestedapps'; Hive='NTUSER'; Key='Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager\SuggestedApps'; Delete=$true; Source='tiny11maker.ps1' }
    @{ Id='cc.startrecs';         Hive='NTUSER';   Key='Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'; Name='Start_IrisRecommendations'; Type='DWord'; Data=0; Source='privacy/disable-suggestions-tips-tricks.md' }
    @{ Id='cc.settingsads';       Hive='NTUSER';   Key='Software\Microsoft\Windows\CurrentVersion\UserProfileEngagement'; Name='ScoobeSystemSettingEnabled'; Type='DWord'; Data=0; Source='privacy/disable-suggestions-tips-tricks.md' }
    @{ Id='cc.startpins';         Hive='SOFTWARE'; Key='Microsoft\PolicyManager\current\device\Start'; Name='ConfigureStartPins'; Type='String'; Data='{"pinnedList": [{}]}'; Source='tiny11maker.ps1' }
    @{ Id='cc.widgets';           Hive='SOFTWARE'; Key='Policies\Microsoft\Dsh'; Name='AllowNewsAndInterests'; Type='DWord'; Data=0; Source='nano11 autounattend' }
    @{ Id='cc.chaticon';          Hive='SOFTWARE'; Key='Policies\Microsoft\Windows\Windows Chat'; Name='ChatIcon'; Type='DWord'; Data=3; Source='tiny11maker.ps1' }
    @{ Id='cc.searchbox';         Hive='SOFTWARE'; Key='Policies\Microsoft\Windows\Explorer'; Name='DisableSearchBoxSuggestions'; Type='DWord'; Data=1; Source='tiny11maker.ps1' }
    @{ Id='cc.cloudsearch';       Hive='SOFTWARE'; Key='Policies\Microsoft\Windows\Windows Search'; Name='AllowCloudSearch'; Type='DWord'; Data=0; Source='privacy/disable-cloud-content-search.md' }
    @{ Id='cc.websearch';         Hive='SOFTWARE'; Key='Policies\Microsoft\Windows\Windows Search'; Name='DisableWebSearch'; Type='DWord'; Data=1; Source='system/disable-windows-search.md' }
    @{ Id='cc.teams';             Hive='SOFTWARE'; Key='Policies\Microsoft\Teams'; Name='DisableInstallation'; Type='DWord'; Data=1; Source='tiny11maker.ps1' }
    @{ Id='cc.newoutlook';        Hive='SOFTWARE'; Key='Policies\Microsoft\Windows\Windows Mail'; Name='PreventRun'; Type='DWord'; Data=1; Source='tiny11maker.ps1' }
    @{ Id='cc.outlookupdate';     Hive='SOFTWARE'; Key='Microsoft\WindowsUpdate\Orchestrator\UScheduler_Oobe\OutlookUpdate'; Delete=$true; Source='tiny11maker.ps1' }
    @{ Id='cc.devhomeupdate';     Hive='SOFTWARE'; Key='Microsoft\WindowsUpdate\Orchestrator\UScheduler_Oobe\DevHomeUpdate'; Delete=$true; Source='tiny11maker.ps1' }
    @{ Id='cc.onedrive.sync';     Hive='SOFTWARE'; Key='Policies\Microsoft\Windows\OneDrive'; Name='DisableFileSyncNGSC'; Type='DWord'; Data=1; Source='privacy/onedrive.md' }
    @{ Id='cc.onedrive.run';      Hive='NTUSER';   Key='Software\Microsoft\Windows\CurrentVersion\Run'; Name='OneDriveSetup'; DeleteValue=$true; Source='privacy/onedrive.md' }

    # --- AI (privacy/disable-microsoft-copilot.md, privacy/disable-recall.md) -----------------------
    @{ Id='ai.copilot.user';      Hive='NTUSER';   Key='Software\Policies\Microsoft\Windows\WindowsCopilot'; Name='TurnOffWindowsCopilot'; Type='DWord'; Data=1; Source='privacy/disable-microsoft-copilot.md' }
    @{ Id='ai.copilot.machine';   Hive='SOFTWARE'; Key='Policies\Microsoft\Windows\WindowsCopilot'; Name='TurnOffWindowsCopilot'; Type='DWord'; Data=1; Source='privacy/disable-microsoft-copilot.md' }
    @{ Id='ai.recall.snap';       Hive='SOFTWARE'; Key='Policies\Microsoft\Windows\WindowsAI'; Name='DisableAIDataAnalysis'; Type='DWord'; Data=1; Source='privacy/disable-recall.md' }
    @{ Id='ai.recall.enable';     Hive='SOFTWARE'; Key='Policies\Microsoft\Windows\WindowsAI'; Name='AllowRecallEnablement'; Type='DWord'; Data=0; Source='privacy/disable-recall.md' }
    @{ Id='ai.clicktodo';         Hive='SOFTWARE'; Key='Policies\Microsoft\Windows\WindowsAI'; Name='DisableClickToDo'; Type='DWord'; Data=1; Source='privacy/disable-recall.md' }
    @{ Id='ai.paint.imagecreator';Hive='SOFTWARE'; Key='Microsoft\Windows\CurrentVersion\Policies\Paint'; Name='DisableImageCreator'; Type='DWord'; Data=1; Source='privacy/disable-microsoft-copilot.md' }
    @{ Id='ai.paint.cocreator';   Hive='SOFTWARE'; Key='Microsoft\Windows\CurrentVersion\Policies\Paint'; Name='DisableCocreator'; Type='DWord'; Data=1; Source='privacy/disable-microsoft-copilot.md' }
    @{ Id='ai.paint.genfill';     Hive='SOFTWARE'; Key='Microsoft\Windows\CurrentVersion\Policies\Paint'; Name='DisableGenerativeFill'; Type='DWord'; Data=1; Source='privacy/disable-microsoft-copilot.md' }
    @{ Id='ai.edge.sidebar';      Hive='SOFTWARE'; Key='Policies\Microsoft\Edge'; Name='HubsSidebarEnabled'; Type='DWord'; Data=0; Source='tiny11maker.ps1' }

    # --- Activity, cross-device, phone link, find my device --------------------------------------
    @{ Id='act.feed';             Hive='SOFTWARE'; Key='Policies\Microsoft\Windows\System'; Name='EnableActivityFeed'; Type='DWord'; Data=0; Source='privacy/disable-activity-history.md' }
    @{ Id='act.publish';          Hive='SOFTWARE'; Key='Policies\Microsoft\Windows\System'; Name='PublishUserActivities'; Type='DWord'; Data=0; Source='privacy/disable-activity-history.md' }
    @{ Id='act.upload';           Hive='SOFTWARE'; Key='Policies\Microsoft\Windows\System'; Name='UploadUserActivities'; Type='DWord'; Data=0; Source='privacy/disable-activity-history.md' }
    @{ Id='act.cdp';              Hive='SOFTWARE'; Key='Policies\Microsoft\Windows\System'; Name='EnableCdp'; Type='DWord'; Data=0; Source='privacy/disable-cross-device-experiences.md' }
    @{ Id='act.mmx';              Hive='SOFTWARE'; Key='Policies\Microsoft\Windows\System'; Name='EnableMmx'; Type='DWord'; Data=0; Source='privacy/disable-phone-linking.md' }
    @{ Id='act.clipcloud';        Hive='SOFTWARE'; Key='Policies\Microsoft\Windows\System'; Name='AllowCrossDeviceClipboard'; Type='DWord'; Data=0; Source='privacy/disable-clipboard.md' }
    @{ Id='act.findmydevice';     Hive='SOFTWARE'; Key='Policies\Microsoft\FindMyDevice'; Name='AllowFindMyDevice'; Type='DWord'; Data=0; Source='privacy/disable-find-my-device.md' }
    @{ Id='act.penloc';           Hive='NTUSER';   Key='Software\Microsoft\Windows NT\CurrentVersion\Windows\Pen\PLOC\Settings'; Name='TrackingEnabled'; Type='DWord'; Data=0; Source='privacy/disable-find-my-device.md' }

    # --- Location (optional, Location=Off) -------------------------------------------------------
    @{ Id='loc.disable';          Hive='SOFTWARE'; Key='Policies\Microsoft\Windows\LocationAndSensors'; Name='DisableLocation'; Type='DWord'; Data=1; When=@{ Location='Off' }; Source='privacy/disable-location-sensors.md' }
    @{ Id='loc.scripting';        Hive='SOFTWARE'; Key='Policies\Microsoft\Windows\LocationAndSensors'; Name='DisableLocationScripting'; Type='DWord'; Data=1; When=@{ Location='Off' }; Source='privacy/disable-location-sensors.md' }
    @{ Id='loc.consent';          Hive='SOFTWARE'; Key='Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\location'; Name='Value'; Type='String'; Data='Deny'; When=@{ Location='Off' }; Source='privacy/disable-location-sensors.md' }
)

Services = @(
    # Telemetry services (system/disable-services-drivers.md, "Telemetry"). Manual/Disabled only, never deleted.
    @{ Id='svc.diagtrack';        Name='DiagTrack';        Start=4; Source='system/disable-services-drivers.md' }
    @{ Id='svc.dmwappush';        Name='dmwappushservice'; Start=4; Source='system/disable-services-drivers.md' }
    @{ Id='svc.wersvc';           Name='WerSvc';           Start=4; Source='privacy/disable-wer.md' }
    @{ Id='svc.mapsbroker';       Name='MapsBroker';       Start=4; Source='system/disable-services-drivers.md' }
    @{ Id='svc.retaildemo';       Name='RetailDemo';       Start=4; Source='system/disable-services-drivers.md' }
    @{ Id='svc.lfsvc';            Name='lfsvc';            Start=4; When=@{ Location='Off' }; Source='privacy/disable-location-sensors.md' }
)

Tasks = @(
    # Disabled at first boot with Disable-ScheduledTask (deleting the XML offline leaves TaskCache orphans).
    @{ Id='task.appraiser';     Path='\Microsoft\Windows\Application Experience\'; Name='Microsoft Compatibility Appraiser'; Source='system/disable-scheduled-tasks.md' }
    @{ Id='task.appraiserexp';  Path='\Microsoft\Windows\Application Experience\'; Name='Microsoft Compatibility Appraiser Exp'; Source='system/disable-scheduled-tasks.md' }
    @{ Id='task.pcaPatchDb';    Path='\Microsoft\Windows\Application Experience\'; Name='PcaPatchDbTask'; Source='system/disable-scheduled-tasks.md' }
    @{ Id='task.progdataupd';   Path='\Microsoft\Windows\Application Experience\'; Name='ProgramDataUpdater'; Source='system/disable-scheduled-tasks.md' }
    @{ Id='task.startupapp';    Path='\Microsoft\Windows\Application Experience\'; Name='StartupAppTask'; Source='system/disable-scheduled-tasks.md' }
    @{ Id='task.autochk';       Path='\Microsoft\Windows\Autochk\'; Name='Proxy'; Source='system/disable-scheduled-tasks.md' }
    @{ Id='task.ceip.consol';   Path='\Microsoft\Windows\Customer Experience Improvement Program\'; Name='Consolidator'; Source='system/disable-scheduled-tasks.md' }
    @{ Id='task.ceip.usb';      Path='\Microsoft\Windows\Customer Experience Improvement Program\'; Name='UsbCeip'; Source='system/disable-scheduled-tasks.md' }
    @{ Id='task.dmclient';      Path='\Microsoft\Windows\Feedback\Siuf\'; Name='DmClient'; Source='system/disable-scheduled-tasks.md' }
    @{ Id='task.dmclientscen';  Path='\Microsoft\Windows\Feedback\Siuf\'; Name='DmClientOnScenarioDownload'; Source='system/disable-scheduled-tasks.md' }
    @{ Id='task.wer.queue';     Path='\Microsoft\Windows\Windows Error Reporting\'; Name='QueueReporting'; Source='system/disable-scheduled-tasks.md' }
    @{ Id='task.diskdiag';      Path='\Microsoft\Windows\DiskDiagnostic\'; Name='Microsoft-Windows-DiskDiagnosticDataCollector'; Source='system/disable-scheduled-tasks.md' }
    @{ Id='task.census';        Path='\Microsoft\Windows\Device Information\'; Name='Device'; Source='system/disable-scheduled-tasks.md' }
    @{ Id='task.censususer';    Path='\Microsoft\Windows\Device Information\'; Name='Device User'; Source='system/disable-scheduled-tasks.md' }
    @{ Id='task.mapsupdate';    Path='\Microsoft\Windows\Maps\'; Name='MapsUpdateTask'; Source='system/disable-scheduled-tasks.md' }
    @{ Id='task.mapstoast';     Path='\Microsoft\Windows\Maps\'; Name='MapsToastTask'; Source='system/disable-scheduled-tasks.md' }
)
}
