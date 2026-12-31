# Builds ThoriumFrameless.exe with the C# compiler that ships with Windows.
$csc = "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe"
& $csc /nologo /target:winexe /optimize+ /r:System.Windows.Forms.dll /r:System.Drawing.dll `
    "/out:$PSScriptRoot\ThoriumFrameless.exe" "$PSScriptRoot\ThoriumFrameless.cs"
exit $LASTEXITCODE
