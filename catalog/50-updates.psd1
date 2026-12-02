# Updates toggle (security/windows-update.md). No mode deletes the update services: that is what breaks the
# Microsoft Store and Gaming Services in nano11. {DisplayVersion} is replaced at build time with the release read
# from the image's own registry (e.g. 26H2), so the pin always matches the ISO.
#   On           stock behaviour
#   SecurityOnly pin release, keep monthly quality/security updates, no WU drivers/optional/CFR/preview/MRT
#   Manual       SecurityOnly + no automatic updates (services stay Manual; "Check for updates" + Store still work)
#   Off          Manual + hard block (only allowed with Gaming=Off)
@{
Registry = @(
    @{ Id='wu.pin.enable';    Hive='SOFTWARE'; Key='Policies\Microsoft\Windows\WindowsUpdate'; Name='TargetReleaseVersion'; Type='DWord'; Data=1; When=@{ Updates='SecurityOnly','Manual','Off' }; Source='security/windows-update.md (Disable Feature Updates)' }
    @{ Id='wu.pin.product';   Hive='SOFTWARE'; Key='Policies\Microsoft\Windows\WindowsUpdate'; Name='ProductVersion'; Type='String'; Data='Windows 11'; When=@{ Updates='SecurityOnly','Manual','Off' }; Source='security/windows-update.md' }
    @{ Id='wu.pin.release';   Hive='SOFTWARE'; Key='Policies\Microsoft\Windows\WindowsUpdate'; Name='TargetReleaseVersionInfo'; Type='String'; Data='{DisplayVersion}'; When=@{ Updates='SecurityOnly','Manual','Off' }; Source='security/windows-update.md' }
    @{ Id='wu.nodrivers';     Hive='SOFTWARE'; Key='Policies\Microsoft\Windows\WindowsUpdate'; Name='ExcludeWUDriversInQualityUpdate'; Type='DWord'; Data=1; When=@{ Updates='SecurityOnly','Manual','Off' }; Source='security/windows-update.md (Disable Driver Updates)'; Note='GPU/chipset drivers come from the vendor instead' }
    @{ Id='wu.nodriversearch';Hive='SOFTWARE'; Key='Policies\Microsoft\Windows\DriverSearching'; Name='DontSearchWindowsUpdate'; Type='DWord'; Data=1; When=@{ Updates='SecurityOnly','Manual','Off' }; Source='security/windows-update.md' }
    @{ Id='wu.nooptional';    Hive='SOFTWARE'; Key='Policies\Microsoft\Windows\WindowsUpdate'; Name='AllowOptionalContent'; Type='DWord'; Data=0; When=@{ Updates='SecurityOnly','Manual','Off' }; Source='security/windows-update.md (Disable Optional Updates)' }
    @{ Id='wu.nocfr';         Hive='SOFTWARE'; Key='Policies\Microsoft\Windows\WindowsUpdate'; Name='AllowTemporaryEnterpriseFeatureControl'; Type='DWord'; Data=0; When=@{ Updates='SecurityOnly','Manual','Off' }; Source='security/windows-update.md (Disable CFR Features)' }
    @{ Id='wu.nopreview';     Hive='SOFTWARE'; Key='Policies\Microsoft\Windows\WindowsUpdate'; Name='ManagePreviewBuildsPolicyValue'; Type='DWord'; Data=1; When=@{ Updates='SecurityOnly','Manual','Off' }; Source='security/windows-update.md (Disable Preview Builds)' }
    @{ Id='wu.nopreview2';    Hive='SOFTWARE'; Key='Policies\Microsoft\Windows\PreviewBuilds'; Name='AllowBuildPreview'; Type='DWord'; Data=0; When=@{ Updates='SecurityOnly','Manual','Off' }; Source='security/windows-update.md (Disable Windows Insider)' }
    @{ Id='wu.nomrt';         Hive='SOFTWARE'; Key='Policies\Microsoft\MRT'; Name='DontOfferThroughWUAU'; Type='DWord'; Data=1; When=@{ Updates='SecurityOnly','Manual','Off' }; Source='security/windows-update.md (Block MRT via WU)' }
    @{ Id='wu.nometadata';    Hive='SOFTWARE'; Key='Policies\Microsoft\Windows\Device Metadata'; Name='PreventDeviceMetadataFromNetwork'; Type='DWord'; Data=1; When=@{ Updates='SecurityOnly','Manual','Off' }; Source='security/windows-update.md (Disable Device Metadata Retrieval)' }

    @{ Id='wu.au.noauto';     Hive='SOFTWARE'; Key='Policies\Microsoft\Windows\WindowsUpdate\AU'; Name='NoAutoUpdate'; Type='DWord'; Data=1; When=@{ Updates='Manual','Off' }; Source='security/windows-update.md (Configure Automatic Updates)' }
    @{ Id='wu.au.options';    Hive='SOFTWARE'; Key='Policies\Microsoft\Windows\WindowsUpdate\AU'; Name='AUOptions'; Type='DWord'; Data=2; When=@{ Updates='Manual','Off' }; Source='security/windows-update.md'; Note='2 = notify before download' }

    # Hard block. The policy text for DoNotConnect... warns Store connectivity can stop working, hence Gaming=Off only.
    @{ Id='wu.off.donotconnect'; Hive='SOFTWARE'; Key='Policies\Microsoft\Windows\WindowsUpdate'; Name='DoNotConnectToWindowsUpdateInternetLocations'; Type='DWord'; Data=1; When=@{ Updates='Off'; Gaming='Off' }; Source='security/windows-update.md / nano11builder.ps1' }
    @{ Id='wu.off.access';       Hive='SOFTWARE'; Key='Policies\Microsoft\Windows\WindowsUpdate'; Name='DisableWindowsUpdateAccess'; Type='DWord'; Data=1; When=@{ Updates='Off'; Gaming='Off' }; Source='security/windows-update.md' }
    @{ Id='wu.off.ux';           Hive='SOFTWARE'; Key='Policies\Microsoft\Windows\WindowsUpdate'; Name='SetDisableUXWUAccess'; Type='DWord'; Data=1; When=@{ Updates='Off'; Gaming='Off' }; Source='security/windows-update.md' }
)

Services = @(
    @{ Id='wu.off.wuauserv';  Name='wuauserv';     Start=4; When=@{ Updates='Off'; Gaming='Off' }; Source='security/windows-update.md' }
    @{ Id='wu.off.uso';       Name='UsoSvc';       Start=4; When=@{ Updates='Off'; Gaming='Off' }; Source='security/windows-update.md' }
    @{ Id='wu.off.medic';     Name='WaaSMedicSvc'; Start=4; When=@{ Updates='Off'; Gaming='Off' }; Source='security/windows-update.md'; Note='otherwise Medic re-enables wuauserv' }
)
}
