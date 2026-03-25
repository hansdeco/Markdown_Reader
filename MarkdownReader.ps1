
<#
    .SYNOPSIS
        GUI Markdown reader and exporter for local documentation folders.

    .DESCRIPTION
        Scans folders for Markdown files, previews content in a styled WinForms viewer,
        and exports single files or full trees via Pandoc.

    .NOTES
        Version: 2.3
        Last updated: 25/03/2026
        Changelog: .\CHANGELOG.md

    .CREATOR
        Hans Decoster
#>

$GLB_scriptVersion     = "2.3"
$GLB_ScriptUpdateDate  = "25/03/2026"
$GLB_ScriptTitel       = "Markdown Reader"

#region ── Assemblies ────────────────────────────────────────────────────────
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
#endregion

$script:isPackagedExecutable = $false
try {
    $currentProcessPath = [System.Diagnostics.Process]::GetCurrentProcess().MainModule.FileName
    $processName = [System.IO.Path]::GetFileNameWithoutExtension($currentProcessPath)
    $script:isPackagedExecutable = @('powershell', 'pwsh', 'powershell_ise') -notcontains $processName
}
catch {
    $script:isPackagedExecutable = $false
}

function Write-AppHostMessage {
    param(
        [string]$Message,
        [string]$Color = 'Gray'
    )

    if ($script:isPackagedExecutable) { return }
    Write-Information ("[{0}] {1}" -f $Color, $Message) -InformationAction Continue
}

function Get-AppAssetPath {
    param([Parameter(Mandatory)][string]$FileName)

    $roots = @()
    if (-not [string]::IsNullOrWhiteSpace($PSScriptRoot)) { $roots += $PSScriptRoot }

    try {
        $startupPath = [System.Windows.Forms.Application]::StartupPath
        if (-not [string]::IsNullOrWhiteSpace($startupPath)) { $roots += $startupPath }
    }
    catch {
        Write-AppHostMessage ("StartupPath detection warning: {0}" -f $_.Exception.Message) 'Yellow'
    }

    try {
        $procDir = [System.IO.Path]::GetDirectoryName([System.Diagnostics.Process]::GetCurrentProcess().MainModule.FileName)
        if (-not [string]::IsNullOrWhiteSpace($procDir)) { $roots += $procDir }
    }
    catch {
        Write-AppHostMessage ("Process directory detection warning: {0}" -f $_.Exception.Message) 'Yellow'
    }

    if (-not [string]::IsNullOrWhiteSpace((Get-Location).Path)) { $roots += (Get-Location).Path }

    $roots = @($roots | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Select-Object -Unique)
    foreach ($root in $roots) {
        $candidate = Join-Path $root $FileName
        if (Test-Path -LiteralPath $candidate -PathType Leaf) { return $candidate }
    }

    if ($roots.Count -gt 0) { return (Join-Path $roots[0] $FileName) }
    return $FileName
}

#region ── IE compatibility (WebBrowser control) ─────────────────────────────
# Force IE11 rendering mode so CSS renders properly inside the WebBrowser control.
try {
    $regPath = "HKCU:\Software\Microsoft\Internet Explorer\Main\FeatureControl\FEATURE_BROWSER_EMULATION"
    $hostExe = [System.IO.Path]::GetFileName([System.Diagnostics.Process]::GetCurrentProcess().MainModule.FileName)
    if (-not (Test-Path $regPath)) { New-Item -Path $regPath -Force | Out-Null }
    Set-ItemProperty -Path $regPath -Name $hostExe -Value 11001 -Type DWord -Force
}
catch {
    Write-AppHostMessage "IE compatibility key not set - rendering may vary." "Yellow"
}
#endregion

#region ── Colors & Fonts ────────────────────────────────────────────────────
$clrBg      = [System.Drawing.ColorTranslator]::FromHtml("#1E1E2E")
$clrCard    = [System.Drawing.ColorTranslator]::FromHtml("#2A2A3D")
$clrInput   = [System.Drawing.ColorTranslator]::FromHtml("#313145")
$clrBorder  = [System.Drawing.ColorTranslator]::FromHtml("#3D3D5C")
$clrText    = [System.Drawing.ColorTranslator]::FromHtml("#CDD6F4")
$clrMuted   = [System.Drawing.ColorTranslator]::FromHtml("#6C7086")
$clrAccent  = [System.Drawing.ColorTranslator]::FromHtml("#0078D4")
$clrSuccess = [System.Drawing.ColorTranslator]::FromHtml("#A6E3A1")
$clrError   = [System.Drawing.ColorTranslator]::FromHtml("#F38BA8")
$clrWarn    = [System.Drawing.ColorTranslator]::FromHtml("#FAB387")
$clrSig     = [System.Drawing.ColorTranslator]::FromHtml("#A6E3A1")
$clrFolder  = [System.Drawing.ColorTranslator]::FromHtml("#FAB387")
$clrFile    = [System.Drawing.ColorTranslator]::FromHtml("#CDD6F4")

$fontMain   = New-Object System.Drawing.Font("Segoe UI",  9)
$fontBold   = New-Object System.Drawing.Font("Segoe UI",  9,  [System.Drawing.FontStyle]::Bold)
$fontSig    = New-Object System.Drawing.Font("Lucida Console", 8)
#endregion

#region ── Script-level state ────────────────────────────────────────────────
$script:allMdFiles   = @()
$script:basePath     = ''
$script:currentFile  = ''
$script:tempHtmlFile = ''
#endregion

# ---------------------------------------------------------------------------
# Helper - styled TextBox
# ---------------------------------------------------------------------------
function Get-StyledTextBox {
    param([int]$X, [int]$Y, [int]$W, [int]$H = 26)
    $tb             = New-Object System.Windows.Forms.TextBox
    $tb.Location    = New-Object System.Drawing.Point($X, $Y)
    $tb.Size        = New-Object System.Drawing.Size($W, $H)
    $tb.BackColor   = $clrInput
    $tb.ForeColor   = $clrText
    $tb.BorderStyle = [System.Windows.Forms.BorderStyle]::FixedSingle
    $tb.Font        = $fontMain
    return $tb
}

# ---------------------------------------------------------------------------
# Helper - styled flat button
# ---------------------------------------------------------------------------
function Get-StyledButton {
    param([string]$Text, [int]$X, [int]$Y, [int]$W, [int]$H,
          [System.Drawing.Color]$Back, [System.Drawing.Color]$Fore,
          [System.Drawing.Font]$Font = $null)
    $btn                            = New-Object System.Windows.Forms.Button
    $btn.Text                       = $Text
    $btn.Location                   = New-Object System.Drawing.Point($X, $Y)
    $btn.Size                       = New-Object System.Drawing.Size($W, $H)
    $btn.FlatStyle                  = [System.Windows.Forms.FlatStyle]::Flat
    $btn.BackColor                  = $Back
    $btn.ForeColor                  = $Fore
    $btn.Cursor                     = [System.Windows.Forms.Cursors]::Hand
    $btn.FlatAppearance.BorderColor = $Back
    $btn.FlatAppearance.BorderSize  = 0
    $btn.Font                       = if ($Font) { $Font } else { $fontMain }
    return $btn
}

# ---------------------------------------------------------------------------
# Helper - row label
# ---------------------------------------------------------------------------
function Get-RowLabel {
    param([string]$Text, [int]$X, [int]$Y, [int]$W = 110, [int]$H = 26)
    $lbl           = New-Object System.Windows.Forms.Label
    $lbl.Text      = $Text
    $lbl.Location  = New-Object System.Drawing.Point($X, $Y)
    $lbl.Size      = New-Object System.Drawing.Size($W, $H)
    $lbl.ForeColor = $clrMuted
    $lbl.TextAlign = [System.Drawing.ContentAlignment]::MiddleLeft
    $lbl.Font      = $fontMain
    return $lbl
}

# ---------------------------------------------------------------------------
# Write-StatusLabel
# ---------------------------------------------------------------------------
function Write-StatusLabel {
    param(
        [Parameter(Mandatory)][System.Windows.Forms.Label]$Label,
        [string]$Text  = '',
        [ValidateSet('ok','fail','warn','info')][string]$State = 'info'
    )
    $Label.Text = $Text
    $Label.ForeColor = switch ($State) {
        'ok'    { $clrSuccess }
        'fail'  { $clrError   }
        'warn'  { $clrWarn    }
        default { $clrMuted   }
    }
}

# ---------------------------------------------------------------------------
# Get-PandocExecutablePath
#   Resolves pandoc.exe via PATH or the uninstall registry.
# ---------------------------------------------------------------------------
function Get-PandocExecutablePath {
    # Check well-known install paths first (fast, avoids PATH scan + fixes per-user MSI detection)
    $knownPaths = @(
        (Join-Path $env:LOCALAPPDATA   'Pandoc\pandoc.exe'),   # per-user MSI default
        (Join-Path $env:ProgramFiles   'Pandoc\pandoc.exe'),   # per-machine MSI
        (Join-Path ${env:ProgramFiles(x86)} 'Pandoc\pandoc.exe')
    )
    foreach ($kp in $knownPaths) {
        if ($kp -and (Test-Path -LiteralPath $kp -PathType Leaf)) { return $kp }
    }

    $cmd = Get-Command pandoc -ErrorAction SilentlyContinue
    if ($cmd -and $cmd.Source -and (Test-Path -LiteralPath $cmd.Source -PathType Leaf)) {
        return $cmd.Source
    }

    $regPaths = @(
        'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*'
    )

    foreach ($rp in $regPaths) {
        $apps = @(Get-ItemProperty $rp -ErrorAction SilentlyContinue | Where-Object { $_.DisplayName -like '*Pandoc*' })
        foreach ($app in $apps) {
            if ($app.InstallLocation) {
                $candidate = Join-Path $app.InstallLocation 'pandoc.exe'
                if (Test-Path -LiteralPath $candidate -PathType Leaf) {
                    return $candidate
                }
            }

            if ($app.DisplayIcon) {
                $candidate = $app.DisplayIcon.Trim('"')
                if ((Test-Path -LiteralPath $candidate -PathType Leaf) -and ([System.IO.Path]::GetFileName($candidate) -ieq 'pandoc.exe')) {
                    return $candidate
                }
            }
        }
    }

    return $null
}

# ---------------------------------------------------------------------------
# Test-PandocInstalled
#   Returns $true when pandoc.exe can be resolved locally.
# ---------------------------------------------------------------------------
# ---------------------------------------------------------------------------
# ConvertTo-ProcessArgumentString
#   Quotes process arguments safely for Start-Process on Windows PowerShell.
# ---------------------------------------------------------------------------
function ConvertTo-ProcessArgumentString {
    param([string[]]$Arguments)

    $escapedArgs = foreach ($arg in $Arguments) {
        if ($null -eq $arg) { continue }
        '"' + ($arg -replace '([\\]*)"', '$1$1\"' -replace '([\\]+)$', '$1$1') + '"'
    }

    return ($escapedArgs -join ' ')
}

# ---------------------------------------------------------------------------
# Wait-ForOutputFile
#   Gives UNC output paths a brief moment to become visible after process exit.
# ---------------------------------------------------------------------------
function Wait-ForOutputFile {
    param(
        [string]$Path,
        [int]$Attempts = 8,
        [int]$DelayMs = 250
    )

    for ($i = 0; $i -lt $Attempts; $i++) {
        if (Test-Path -LiteralPath $Path -PathType Leaf -ErrorAction SilentlyContinue) {
            return $true
        }
        Start-Sleep -Milliseconds $DelayMs
    }

    return $false
}

function Test-PandocInstalled {
    return [bool](Get-PandocExecutablePath)
}

# ---------------------------------------------------------------------------
# Get-WkhtmltopdfExecutablePath
#   Resolves wkhtmltopdf.exe via PATH, common install folders or the uninstall registry.
# ---------------------------------------------------------------------------
function Get-WkhtmltopdfExecutablePath {
    $cmd = Get-Command wkhtmltopdf -ErrorAction SilentlyContinue
    if ($cmd -and $cmd.Source -and (Test-Path -LiteralPath $cmd.Source -PathType Leaf)) {
        return $cmd.Source
    }

    $candidates = @(
        'C:\Program Files\wkhtmltopdf\bin\wkhtmltopdf.exe'
        'C:\Program Files\wkhtmltopdf\wkhtmltopdf.exe'
        'C:\Program Files (x86)\wkhtmltopdf\bin\wkhtmltopdf.exe'
        'C:\Program Files (x86)\wkhtmltopdf\wkhtmltopdf.exe'
    )

    $regPaths = @(
        'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*'
        'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*'
        'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*'
    )

    foreach ($rp in $regPaths) {
        $apps = @(Get-ItemProperty $rp -ErrorAction SilentlyContinue | Where-Object {
            $_.DisplayName -like '*wkhtmltox*' -or $_.DisplayName -like '*wkhtmltopdf*'
        })
        foreach ($app in $apps) {
            if ($app.InstallLocation) {
                $candidates += Join-Path $app.InstallLocation 'wkhtmltopdf.exe'
                $candidates += Join-Path $app.InstallLocation 'bin\wkhtmltopdf.exe'
            }
            if ($app.DisplayIcon) {
                $candidates += $app.DisplayIcon.Trim('"')
            }
            if ($app.UninstallString) {
                $uninstallExe = $app.UninstallString.Trim('"')
                $uninstallDir = [System.IO.Path]::GetDirectoryName($uninstallExe)
                if ($uninstallDir) {
                    $candidates += Join-Path $uninstallDir 'wkhtmltopdf.exe'
                    $candidates += Join-Path $uninstallDir 'bin\wkhtmltopdf.exe'
                }
            }
        }
    }

    foreach ($candidate in ($candidates | Where-Object { $_ } | Select-Object -Unique)) {
        if ((Test-Path -LiteralPath $candidate -PathType Leaf) -and ([System.IO.Path]::GetFileName($candidate) -ieq 'wkhtmltopdf.exe')) {
            return $candidate
        }
    }

    return $null
}

function Test-WkhtmltopdfInstalled {
    return [bool](Get-WkhtmltopdfExecutablePath)
}

# ---------------------------------------------------------------------------
# Get-MiKTeXExecutablePath
#   Resolves pdflatex.exe / MiKTeX via PATH or the uninstall registry.
# ---------------------------------------------------------------------------
function Get-MiKTeXExecutablePath {
    $cmd = Get-Command pdflatex -ErrorAction SilentlyContinue
    if ($cmd -and $cmd.Source -and (Test-Path -LiteralPath $cmd.Source -PathType Leaf)) {
        return $cmd.Source
    }

    $regPaths = @(
        'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*'
        'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*'
        'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*'
    )

    foreach ($rp in $regPaths) {
        $apps = @(Get-ItemProperty $rp -ErrorAction SilentlyContinue | Where-Object { $_.DisplayName -like '*MiKTeX*' })
        foreach ($app in $apps) {
            $candidates = @()
            if ($app.InstallLocation) {
                $candidates += Join-Path $app.InstallLocation 'miktex\bin\x64\pdflatex.exe'
                $candidates += Join-Path $app.InstallLocation 'miktex\bin\pdflatex.exe'
                $candidates += Join-Path $app.InstallLocation 'bin\x64\pdflatex.exe'
                $candidates += Join-Path $app.InstallLocation 'bin\pdflatex.exe'
            }
            if ($app.DisplayIcon) {
                $candidates += $app.DisplayIcon.Trim('"')
            }
            foreach ($candidate in $candidates) {
                if ($candidate -and (Test-Path -LiteralPath $candidate -PathType Leaf) -and ([System.IO.Path]::GetFileName($candidate) -ieq 'pdflatex.exe')) {
                    return $candidate
                }
            }
        }
    }

    return $null
}

function Test-MiKTeXInstalled {
    return [bool](Get-MiKTeXExecutablePath)
}

function Test-PdfEngineInstalled {
    return (Test-WkhtmltopdfInstalled) -or (Test-MiKTeXInstalled)
}

function Get-PreferredPdfEnginePath {
    $wkhtml = Get-WkhtmltopdfExecutablePath
    if ($wkhtml) {
        return $wkhtml
    }

    $miktex = Get-MiKTeXExecutablePath
    if ($miktex) {
        return $miktex
    }

    return $null
}

# ---------------------------------------------------------------------------
# Sync-DependencyUi
#   Syncs installer visibility and export button availability.
# ---------------------------------------------------------------------------
function Sync-DependencyUi {
    $pandocInstallerPath = Get-AppAssetPath -FileName 'pandoc.msi'
    $wkhtmlInstallerPath = Get-AppAssetPath -FileName 'wkhtmltox.exe'
    $miktexInstallerPath = Get-AppAssetPath -FileName 'miktex.exe'
    $pandocInstalled     = Test-PandocInstalled
    $wkhtmlInstalled     = Test-WkhtmltopdfInstalled
    $miktexInstalled     = Test-MiKTeXInstalled
    $pdfEngineInstalled  = $wkhtmlInstalled -or $miktexInstalled

    $pandocInstallerAvailable = Test-Path -LiteralPath $pandocInstallerPath -PathType Leaf
    $wkhtmlInstallerAvailable = Test-Path -LiteralPath $wkhtmlInstallerPath -PathType Leaf
    $miktexInstallerAvailable = Test-Path -LiteralPath $miktexInstallerPath -PathType Leaf

    $canInstallPandoc = (-not $pandocInstalled) -and $pandocInstallerAvailable
    $canInstallPdfEngine = (-not $pdfEngineInstalled) -and ($wkhtmlInstallerAvailable -or $miktexInstallerAvailable)
    $pandocButton.Visible = $canInstallPandoc -or $canInstallPdfEngine
    $pandocButton.Enabled = $pandocButton.Visible
    if ($canInstallPandoc -and $canInstallPdfEngine) {
        $pandocButton.Text = 'Install deps'
    }
    elseif ($canInstallPandoc) {
        $pandocButton.Text = 'Install Pandoc'
    }
    elseif ($canInstallPdfEngine) {
        $pandocButton.Text = 'Install PDF'
    }
    else {
        $pandocButton.Text = 'Install deps'
    }

    $hasCurrentFile     = -not [string]::IsNullOrWhiteSpace($script:currentFile)
    $hasTreeFiles       = $script:allMdFiles.Count -gt 0
    $filePdfBtn.Visible = $pandocInstalled -and $pdfEngineInstalled
    $treePdfBtn.Visible = $pandocInstalled -and $pdfEngineInstalled
    $fileExpBtn.Visible = $pandocInstalled
    $treeExpBtn.Visible = $pandocInstalled
    $filePdfBtn.Enabled = $pandocInstalled -and $pdfEngineInstalled -and $hasCurrentFile
    $treePdfBtn.Enabled = $pandocInstalled -and $pdfEngineInstalled -and $hasTreeFiles
    $fileExpBtn.Enabled = $pandocInstalled -and $hasCurrentFile
    $treeExpBtn.Enabled = $pandocInstalled -and $hasTreeFiles
}

# ---------------------------------------------------------------------------
# Show-PandocInstallWindow
#   Runs pandoc.msi silently via msiexec, tails the installer log and
#   streams filtered output to a styled output window.
# ---------------------------------------------------------------------------
function Show-PandocInstallWindow {
    param(
        [string]$PandocMsiPath,
        [string]$WkhtmltoxExePath,
        [string]$MiKTeXExePath
    )

    $iForm                 = New-Object System.Windows.Forms.Form
    $iForm.Text            = 'Install dependencies'
    $iForm.ClientSize      = New-Object System.Drawing.Size(720, 490)
    $iForm.StartPosition   = 'CenterParent'
    $iForm.FormBorderStyle = 'FixedDialog'
    $iForm.MaximizeBox     = $false
    $iForm.MinimizeBox     = $false
    $iForm.BackColor       = $clrBg
    $iForm.Font            = $fontMain

    $iTitleLbl           = New-Object System.Windows.Forms.Label
    $iTitleLbl.Text      = 'Pandoc / PDF engine  -  Installation'
    $iTitleLbl.Location  = New-Object System.Drawing.Point(16, 14)
    $iTitleLbl.Size      = New-Object System.Drawing.Size(688, 26)
    $iTitleLbl.ForeColor = $clrAccent
    $iTitleLbl.Font      = New-Object System.Drawing.Font('Segoe UI', 12, [System.Drawing.FontStyle]::Bold)
    $iForm.Controls.Add($iTitleLbl)

    $iSrcLbl           = New-Object System.Windows.Forms.Label
    $iSrcLbl.Text      = 'Dependencies are prepared from the script folder.'
    $iSrcLbl.Location  = New-Object System.Drawing.Point(16, 44)
    $iSrcLbl.Size      = New-Object System.Drawing.Size(688, 18)
    $iSrcLbl.ForeColor = $clrMuted
    $iForm.Controls.Add($iSrcLbl)

    $iSep           = New-Object System.Windows.Forms.Label
    $iSep.Location  = New-Object System.Drawing.Point(0, 70)
    $iSep.Size      = New-Object System.Drawing.Size(720, 1)
    $iSep.BackColor = $clrBorder
    $iForm.Controls.Add($iSep)

    $iRtb             = New-Object System.Windows.Forms.RichTextBox
    $iRtb.Location    = New-Object System.Drawing.Point(16, 78)
    $iRtb.Size        = New-Object System.Drawing.Size(688, 320)
    $iRtb.BackColor   = $clrInput
    $iRtb.ForeColor   = $clrText
    $iRtb.Font        = New-Object System.Drawing.Font('Consolas', 9)
    $iRtb.ReadOnly    = $true
    $iRtb.BorderStyle = [System.Windows.Forms.BorderStyle]::None
    $iRtb.ScrollBars  = [System.Windows.Forms.RichTextBoxScrollBars]::Vertical
    $iRtb.WordWrap    = $false
    $iForm.Controls.Add($iRtb)

    $iProg                       = New-Object System.Windows.Forms.ProgressBar
    $iProg.Location              = New-Object System.Drawing.Point(16, 408)
    $iProg.Size                  = New-Object System.Drawing.Size(688, 16)
    $iProg.Style                 = [System.Windows.Forms.ProgressBarStyle]::Marquee
    $iProg.MarqueeAnimationSpeed = 25
    $iForm.Controls.Add($iProg)

    $iStatusLbl           = New-Object System.Windows.Forms.Label
    $iStatusLbl.Text      = 'Waiting...'
    $iStatusLbl.Location  = New-Object System.Drawing.Point(16, 432)
    $iStatusLbl.Size      = New-Object System.Drawing.Size(570, 22)
    $iStatusLbl.ForeColor = $clrMuted
    $iForm.Controls.Add($iStatusLbl)

    $iCloseBtn         = Get-StyledButton 'Close' 624 430 80 28 $clrCard $clrMuted
    $iCloseBtn.Enabled = $true
    $iForm.Controls.Add($iCloseBtn)
    $iCloseBtn.Add_Click({ $iForm.Close() })

    $addLine = {
        param([string]$Text, [System.Drawing.Color]$Color)
        $iRtb.SelectionStart  = $iRtb.TextLength
        $iRtb.SelectionLength = 0
        $iRtb.SelectionColor  = $Color
        $iRtb.AppendText("$Text`n")
        $iRtb.ScrollToCaret()
    }

    $installQueue = @()
    if ((-not (Test-PandocInstalled)) -and (Test-Path -LiteralPath $PandocMsiPath -PathType Leaf)) {
        $installQueue += @{ Name = 'Pandoc'; Type = 'msi'; Path = $PandocMsiPath }
    }
    if (-not (Test-PdfEngineInstalled)) {
        if (Test-Path -LiteralPath $WkhtmltoxExePath -PathType Leaf) {
            $installQueue += @{ Name = 'wkhtmltox'; Type = 'exe'; Path = $WkhtmltoxExePath }
        }
        elseif (Test-Path -LiteralPath $MiKTeXExePath -PathType Leaf) {
            $installQueue += @{ Name = 'MiKTeX'; Type = 'exe'; Path = $MiKTeXExePath }
        }
    }

    $st = @{
        Queue            = $installQueue
        Index            = 0
        Proc             = $null
        LogPath          = ''
        Lines            = 0
        Failed           = $false
        CurrentName      = ''
        CurrentStartedAt = $null
        LastHeartbeatAt  = $null
        CurrentType      = ''
        DetectionAnnounced = $false
    }

    $iTimer          = New-Object System.Windows.Forms.Timer
    $iTimer.Interval = 500

    $testInstalledForPackage = {
        param([string]$PackageName)
        switch ($PackageName) {
            'Pandoc'    { return (Test-PandocInstalled) }
            'wkhtmltox' { return (Test-PdfEngineInstalled) }
            'MiKTeX'    { return (Test-PdfEngineInstalled) }
            default     { return $false }
        }
    }
    $startNextInstall = {
        if ($st.Queue.Count -eq 0) {
            & $addLine 'No missing dependencies with an available installer were found.' $clrWarn
            $iStatusLbl.Text      = 'No installations required.'
            $iStatusLbl.ForeColor = $clrWarn
            $iProg.Style          = [System.Windows.Forms.ProgressBarStyle]::Continuous
            $iProg.Value          = 100
            $iCloseBtn.Enabled    = $true
            $iTimer.Stop()
            return
        }

        if ($st.Index -ge $st.Queue.Count) {
            $iTimer.Stop()
            $iProg.Style = [System.Windows.Forms.ProgressBarStyle]::Continuous
            $iProg.Value = 100
            if (-not $st.Failed) {
                & $addLine '' $clrText
                & $addLine 'All installers completed successfully.' $clrSuccess
                $iStatusLbl.Text      = 'Installation completed.'
                $iStatusLbl.ForeColor = $clrSuccess
            }
            $iCloseBtn.Enabled = $true
            return
        }

        $pkg = $st.Queue[$st.Index]
        if (-not (Test-Path -LiteralPath $pkg.Path -PathType Leaf)) {
            & $addLine '' $clrText
            & $addLine ("{0} installer not found: {1}" -f $pkg.Name, $pkg.Path) $clrError
            $iStatusLbl.Text      = ("{0} installer not found." -f $pkg.Name)
            $iStatusLbl.ForeColor = $clrError
            $iProg.Style          = [System.Windows.Forms.ProgressBarStyle]::Continuous
            $st.Failed            = $true
            $iCloseBtn.Enabled    = $true
            $iTimer.Stop()
            return
        }

        $st.CurrentName        = $pkg.Name
        $st.CurrentType        = $pkg.Type
        $st.CurrentStartedAt   = Get-Date
        $st.LastHeartbeatAt    = $st.CurrentStartedAt
        $st.LogPath            = ''
        $st.Lines              = 0
        $st.DetectionAnnounced = $false

        & $addLine '' $clrText
        & $addLine ("Step {0}/{1}: {2}" -f ($st.Index + 1), $st.Queue.Count, $pkg.Name) $clrAccent
        & $addLine ("Source : {0}" -f $pkg.Path) $clrMuted

        try {
            if ($pkg.Type -eq 'msi') {
                $st.LogPath = Join-Path $env:TEMP ("pandoc_install_{0}.log" -f (Get-Random))
                & $addLine ("Log   : {0}" -f $st.LogPath) $clrMuted
                & $addLine 'Starting msiexec in silent mode...' $clrText
                & $addLine 'Please wait while Windows installs this dependency.' $clrMuted
                $iStatusLbl.Text = ("Installing {0} ({1}/{2})..." -f $pkg.Name, ($st.Index + 1), $st.Queue.Count)
                $st.Proc = Start-Process msiexec -ArgumentList "/i `"$($pkg.Path)`" /qn /l*v `"$($st.LogPath)`"" -PassThru -ErrorAction Stop
            }
            else {
                $silentArgs = if ($pkg.Name -eq 'MiKTeX') { '--unattended' } else { '/S' }
                & $addLine ("Starting {0} installer with arguments {1}..." -f $pkg.Name, $silentArgs) $clrText
                & $addLine 'If Windows shows a UAC or installer prompt, please confirm it.' $clrWarn
                & $addLine 'The installer window may appear in the foreground.' $clrMuted
                $iStatusLbl.Text = ("Waiting for {0} installer ({1}/{2})..." -f $pkg.Name, ($st.Index + 1), $st.Queue.Count)
                $st.Proc = Start-Process -FilePath $pkg.Path -ArgumentList $silentArgs -PassThru -WindowStyle Normal -ErrorAction Stop
            }
        }
        catch {
            & $addLine ("Unable to start installer: {0}" -f $_.Exception.Message) $clrError
            $iStatusLbl.Text      = 'Unable to start installer.'
            $iStatusLbl.ForeColor = $clrError
            $iProg.Style          = [System.Windows.Forms.ProgressBarStyle]::Continuous
            $st.Failed            = $true
            $iCloseBtn.Enabled    = $true
            $iTimer.Stop()
            return
        }
        $iTimer.Start()
    }

    $iTimer.Add_Tick({
        if ($st.LogPath -and (Test-Path -LiteralPath $st.LogPath -ErrorAction SilentlyContinue)) {
            try {
                $all = [System.IO.File]::ReadAllLines($st.LogPath, [System.Text.Encoding]::Unicode)
                if ($all.Count -gt $st.Lines) {
                    foreach ($ln in $all[$st.Lines..($all.Count - 1)]) {
                        $t = $ln.Trim()
                        if (-not $t) { continue }
                        if     ($t -imatch 'error|fail')              { & $addLine $t $clrError   }
                        elseif ($t -imatch 'warning')                 { & $addLine $t $clrWarn    }
                        elseif ($t -match '^Action \d')              { & $addLine $t $clrText    }
                        elseif ($t -imatch 'success|complet|restart') { & $addLine $t $clrSuccess }
                    }
                    $st.Lines           = $all.Count
                    $st.LastHeartbeatAt = Get-Date
                }
            }
            catch {
                Write-AppHostMessage ("Installer log read warning: {0}" -f $_.Exception.Message) 'Yellow'
            }
        }

        if ($null -ne $st.Proc -and -not $st.Proc.HasExited) {
            $now = Get-Date
            $elapsed = [int](New-TimeSpan -Start $st.CurrentStartedAt -End $now).TotalSeconds
            $sinceHeartbeat = [int](New-TimeSpan -Start $st.LastHeartbeatAt -End $now).TotalSeconds
            $isDetected = & $testInstalledForPackage $st.CurrentName
            if ($isDetected -and -not $st.DetectionAnnounced) {
                & $addLine ("{0} was detected locally." -f $st.CurrentName) $clrSuccess
                & $addLine 'You can close this window if the installation looks complete.' $clrWarn
                $st.DetectionAnnounced = $true
                $iCloseBtn.Enabled = $true
            }
            if ($sinceHeartbeat -ge 5) {
                if ($isDetected -and $elapsed -ge 10) {
                    & $addLine ("{0} appears installed. Continuing to the next step..." -f $st.CurrentName) $clrSuccess
                    $iStatusLbl.Text = ("Detected: {0}. Continuing..." -f $st.CurrentName)
                    $st.Proc = $null
                    $st.Index++
                    if ($st.Index -lt $st.Queue.Count) {
                        $nextPkg = $st.Queue[$st.Index]
                        & $addLine ("Preparing next installer: {0}" -f $nextPkg.Name) $clrAccent
                        $iStatusLbl.Text = ("Preparing next installer: {0}" -f $nextPkg.Name)
                    }
                    [System.Windows.Forms.Application]::DoEvents()
                    & $startNextInstall
                    return
                }
                if ($st.LogPath) {
                    & $addLine ("Still working on {0}... ({1}s elapsed)" -f $st.CurrentName, $elapsed) $clrMuted
                    $iStatusLbl.Text = ("Installing {0}... {1}s elapsed" -f $st.CurrentName, $elapsed)
                }
                else {
                    & $addLine ("Waiting for {0} installer to finish... ({1}s elapsed)" -f $st.CurrentName, $elapsed) $clrMuted
                    & $addLine 'If you see a security or installer dialog, please complete it to continue.' $clrWarn
                    $iStatusLbl.Text = ("Waiting for user action in {0} installer... {1}s elapsed" -f $st.CurrentName, $elapsed)
                }
                $st.LastHeartbeatAt = $now
            }
        }

        if ($null -ne $st.Proc) {
            try { $st.Proc.Refresh() }
            catch {
                Write-AppHostMessage ("Process refresh warning: {0}" -f $_.Exception.Message) 'Yellow'
            }
        }
        if ($null -ne $st.Proc -and $st.Proc.HasExited) {
            $pkg = $st.Queue[$st.Index]
            $null = $st.Proc.WaitForExit(3000)   # timeout prevents UI freeze on bad process handles
            $exitCode = try { [int]$st.Proc.ExitCode } catch { -1 }
            $st.Proc = $null

            & $addLine '' $clrText
            $detectedAfterExit = & $testInstalledForPackage $pkg.Name
            & $addLine '' $clrText
            if ($exitCode -eq 0 -or $exitCode -eq 3010 -or $exitCode -eq 1641 -or $detectedAfterExit) {
                if ($detectedAfterExit -and $exitCode -ne 0 -and $exitCode -ne 3010 -and $exitCode -ne 1641) {
                    & $addLine ("{0} was detected locally after the installer exited with code {1}." -f $pkg.Name, $exitCode) $clrWarn
                }
                else {
                    & $addLine ("{0} installation finished with exit code {1}." -f $pkg.Name, $exitCode) $clrSuccess
                }
                if ($exitCode -eq 3010 -or $exitCode -eq 1641) {
                    & $addLine 'A system restart may be required to finish setup.' $clrWarn
                }
                $iStatusLbl.Text      = ("Installed: {0}" -f $pkg.Name)
                $iStatusLbl.ForeColor = $clrSuccess
                $st.Index++
                if ($st.Index -lt $st.Queue.Count) {
                    $nextPkg = $st.Queue[$st.Index]
                    & $addLine ("Preparing next installer: {0}" -f $nextPkg.Name) $clrAccent
                    $iStatusLbl.Text = ("Preparing next installer: {0}" -f $nextPkg.Name)
                }
                [System.Windows.Forms.Application]::DoEvents()
                & $startNextInstall
            }
            else {
                & $addLine ("{0} installation failed (exit code {1})." -f $pkg.Name, $exitCode) $clrError
                & $addLine 'Please review the log above and resolve any blocked installer prompts before retrying.' $clrWarn
                $iStatusLbl.Text      = ("Installation failed for {0}." -f $pkg.Name)
                $iStatusLbl.ForeColor = $clrError
                $iProg.Style          = [System.Windows.Forms.ProgressBarStyle]::Continuous
                $st.Failed            = $true
                $iTimer.Stop()
                $iCloseBtn.Enabled    = $true
            }
        }
    })

    $iForm.Add_Shown({
        & $addLine ("Installer source folder: {0}" -f $PSScriptRoot) $clrMuted
        if ($st.Queue.Count -gt 0) {
            & $addLine ("Planned installations: {0}" -f (($st.Queue | ForEach-Object { $_.Name }) -join ', ')) $clrMuted
        }
        & $addLine '' $clrMuted
        & $startNextInstall
    })

    $iForm.Add_FormClosing({
        $iTimer.Stop()
        $iTimer.Dispose()
    })

    $null = $iForm.ShowDialog()
}
# ---------------------------------------------------------------------------
# Show-FormatPicker
#   Modal dialog to choose a Pandoc output format.
#   Returns a hashtable with Fmt, Ext, Label, or $null when cancelled.
# ---------------------------------------------------------------------------
function Show-FormatPicker {
    param([string]$Title = "Choose export format")

    $formats = @(
        @{ Label = 'Word (.docx)';           Fmt = 'docx';      Ext = '.docx' },
        @{ Label = 'OpenDocument (.odt)';    Fmt = 'odt';       Ext = '.odt'  },
        @{ Label = 'HTML (.html)';           Fmt = 'html';      Ext = '.html' },
        @{ Label = 'EPUB (.epub)';           Fmt = 'epub';      Ext = '.epub' },
        @{ Label = 'Rich Text (.rtf)';       Fmt = 'rtf';       Ext = '.rtf'  },
        @{ Label = 'Plain text (.txt)';      Fmt = 'plain';     Ext = '.txt'  },
        @{ Label = 'LaTeX (.tex)';           Fmt = 'latex';     Ext = '.tex'  },
        @{ Label = 'reStructuredText (.rst)';Fmt = 'rst';       Ext = '.rst'  },
        @{ Label = 'AsciiDoc (.adoc)';       Fmt = 'asciidoc';  Ext = '.adoc' },
        @{ Label = 'MediaWiki (.wiki)';      Fmt = 'mediawiki'; Ext = '.wiki' },
        @{ Label = 'PDF (.pdf)';             Fmt = 'pdf';       Ext = '.pdf'  }
    )

    $pForm                 = New-Object System.Windows.Forms.Form
    $pForm.Text            = $Title
    $pForm.ClientSize      = New-Object System.Drawing.Size(380, 390)
    $pForm.StartPosition   = 'CenterParent'
    $pForm.FormBorderStyle = 'FixedDialog'
    $pForm.MaximizeBox     = $false
    $pForm.MinimizeBox     = $false
    $pForm.BackColor       = $clrBg
    $pForm.Font            = $fontMain

    $pTitleLbl           = New-Object System.Windows.Forms.Label
    $pTitleLbl.Text      = "Select output format"
    $pTitleLbl.Location  = New-Object System.Drawing.Point(16, 14)
    $pTitleLbl.Size      = New-Object System.Drawing.Size(348, 22)
    $pTitleLbl.ForeColor = $clrAccent
    $pTitleLbl.Font      = New-Object System.Drawing.Font("Segoe UI", 11, [System.Drawing.FontStyle]::Bold)
    $pForm.Controls.Add($pTitleLbl)

    $pList              = New-Object System.Windows.Forms.ListBox
    $pList.Location     = New-Object System.Drawing.Point(16, 44)
    $pList.Size         = New-Object System.Drawing.Size(348, 264)
    $pList.BackColor    = $clrInput
    $pList.ForeColor    = $clrText
    $pList.BorderStyle  = [System.Windows.Forms.BorderStyle]::None
    $pList.Font         = New-Object System.Drawing.Font("Segoe UI", 10)
    $pList.ItemHeight   = 24
    foreach ($f in $formats) { $null = $pList.Items.Add($f.Label) }
    $pList.SelectedIndex = 0
    $pForm.Controls.Add($pList)

    $pNoteLbl           = New-Object System.Windows.Forms.Label
    $pNoteLbl.Text      = "PDF requires an external PDF engine (wkhtmltox or MiKTeX)."
    $pNoteLbl.Location  = New-Object System.Drawing.Point(16, 316)
    $pNoteLbl.Size      = New-Object System.Drawing.Size(348, 32)
    $pNoteLbl.ForeColor = $clrMuted
    $pNoteLbl.Font      = New-Object System.Drawing.Font("Segoe UI", 8)
    $pForm.Controls.Add($pNoteLbl)

    $pOkBtn     = Get-StyledButton "Export"  184 354 92 28 $clrAccent ([System.Drawing.Color]::White)
    $pCancelBtn = Get-StyledButton "Cancel"  282 354 92 28 $clrCard   $clrMuted
    $pForm.Controls.Add($pOkBtn)
    $pForm.Controls.Add($pCancelBtn)
    $pForm.AcceptButton = $pOkBtn
    $pForm.CancelButton = $pCancelBtn

    $confirm = {
        $i = $pList.SelectedIndex
        if ($i -ge 0) {
            $pForm.Tag          = $formats[$i]
            $pForm.DialogResult = [System.Windows.Forms.DialogResult]::OK
            $pForm.Close()
        }
    }

    $pOkBtn.Add_Click($confirm)
    $pList.Add_DoubleClick($confirm)
    $pCancelBtn.Add_Click({ $pForm.Close() })

    $null = $pForm.ShowDialog()

    return $pForm.Tag
}

# ---------------------------------------------------------------------------
# Show-ExportWindow
#   Exports a single file to the chosen format via Pandoc.
#   Output lands next to the source file.
# ---------------------------------------------------------------------------
function Show-ExportWindow {
    param(
        [string]$InputFile,
        [string]$PandocFmt,
        [string]$OutputExt,
        [string]$FmtLabel
    )

    if (-not $InputFile -or -not (Test-Path -LiteralPath $InputFile -PathType Leaf)) {
        [System.Windows.Forms.MessageBox]::Show(
            "File not found: $InputFile",
            "Export", 0, 48) | Out-Null
        return
    }

    $selectedPandocFmt = $PandocFmt
    $selectedOutputExt = $OutputExt

    $fi = Get-Item -LiteralPath $InputFile

    # ── Window ───────────────────────────────────────────────────────────────
    $eForm                 = New-Object System.Windows.Forms.Form
    $eForm.Text            = "Export - $($fi.Name) → $FmtLabel"
    $eForm.ClientSize      = New-Object System.Drawing.Size(720, 460)
    $eForm.StartPosition   = 'CenterParent'
    $eForm.FormBorderStyle = 'FixedDialog'
    $eForm.MaximizeBox     = $false
    $eForm.MinimizeBox     = $false
    $eForm.BackColor       = $clrBg
    $eForm.Font            = $fontMain

    $eTitleLbl           = New-Object System.Windows.Forms.Label
    $eTitleLbl.Text      = "Export to $FmtLabel"
    $eTitleLbl.Location  = New-Object System.Drawing.Point(16, 14)
    $eTitleLbl.Size      = New-Object System.Drawing.Size(688, 26)
    $eTitleLbl.ForeColor = $clrAccent
    $eTitleLbl.Font      = New-Object System.Drawing.Font("Segoe UI", 12, [System.Drawing.FontStyle]::Bold)
    $eForm.Controls.Add($eTitleLbl)

    $eFileLbl           = New-Object System.Windows.Forms.Label
    $eFileLbl.Text      = $fi.Name
    $eFileLbl.Location  = New-Object System.Drawing.Point(16, 44)
    $eFileLbl.Size      = New-Object System.Drawing.Size(688, 18)
    $eFileLbl.ForeColor = $clrMuted
    $eForm.Controls.Add($eFileLbl)

    $eSep           = New-Object System.Windows.Forms.Label
    $eSep.Location  = New-Object System.Drawing.Point(0, 70)
    $eSep.Size      = New-Object System.Drawing.Size(720, 1)
    $eSep.BackColor = $clrBorder
    $eForm.Controls.Add($eSep)

    $eRtb             = New-Object System.Windows.Forms.RichTextBox
    $eRtb.Location    = New-Object System.Drawing.Point(16, 78)
    $eRtb.Size        = New-Object System.Drawing.Size(688, 292)
    $eRtb.BackColor   = $clrInput
    $eRtb.ForeColor   = $clrText
    $eRtb.Font        = New-Object System.Drawing.Font("Consolas", 9)
    $eRtb.ReadOnly    = $true
    $eRtb.BorderStyle = [System.Windows.Forms.BorderStyle]::None
    $eRtb.ScrollBars  = [System.Windows.Forms.RichTextBoxScrollBars]::Vertical
    $eRtb.WordWrap    = $false
    $eForm.Controls.Add($eRtb)

    $eProg          = New-Object System.Windows.Forms.ProgressBar
    $eProg.Location = New-Object System.Drawing.Point(16, 380)
    $eProg.Size     = New-Object System.Drawing.Size(688, 16)
    $eProg.Style    = [System.Windows.Forms.ProgressBarStyle]::Marquee
    $eForm.Controls.Add($eProg)

    $eStatusLbl           = New-Object System.Windows.Forms.Label
    $eStatusLbl.Text      = "Waiting..."
    $eStatusLbl.Location  = New-Object System.Drawing.Point(16, 404)
    $eStatusLbl.Size      = New-Object System.Drawing.Size(370, 22)
    $eStatusLbl.ForeColor = $clrMuted
    $eForm.Controls.Add($eStatusLbl)

    $eOpenBtn         = Get-StyledButton "Open file" 390 400 200 28 $clrSuccess ([System.Drawing.Color]::Black)
    $eOpenBtn.Visible = $false
    $eForm.Controls.Add($eOpenBtn)

    $eCloseBtn         = Get-StyledButton "Close" 614 400 92 28 $clrCard $clrMuted
    $eCloseBtn.Enabled = $false
    $eForm.Controls.Add($eCloseBtn)
    $eCloseBtn.Add_Click({ $eForm.Close() })

    # ── Helper: coloured line ────────────────────────────────────────────────
    $addLine = {
        param([string]$Text, [System.Drawing.Color]$Color)
        $eRtb.SelectionStart  = $eRtb.TextLength
        $eRtb.SelectionLength = 0
        $eRtb.SelectionColor  = $Color
        $eRtb.AppendText("$Text`n")
        $eRtb.ScrollToCaret()
    }

    # ── Mutable state ────────────────────────────────────────────────────────
    $st = @{
        Proc    = $null
        ErrFile = ''
        OutPath = ''
    }

    # ── Timer: poll pandoc process ───────────────────────────────────────────
    $eTimer          = New-Object System.Windows.Forms.Timer
    $eTimer.Interval = 250
    $eTimer.Add_Tick({
        if ($null -eq $st.Proc -or -not $st.Proc.HasExited) { return }

        $eTimer.Stop()
        $errLines = $null
        if ($st.ErrFile -and (Test-Path -LiteralPath $st.ErrFile -ErrorAction SilentlyContinue)) {
            $errLines = Get-Content -LiteralPath $st.ErrFile -ErrorAction SilentlyContinue
            Remove-Item -LiteralPath $st.ErrFile -Force -ErrorAction SilentlyContinue
        }
        $null = $st.Proc.WaitForExit(3000)
        $exitCode  = try { [int]$st.Proc.ExitCode } catch { -1 }
        $outExists = Wait-ForOutputFile -Path $st.OutPath

        if ($errLines) {
            & $addLine '' $clrText
            foreach ($ln in $errLines) {
                if ($ln.Trim()) {
                    $col = if ($ln -imatch 'error|fail') { $clrError }
                           elseif ($ln -imatch 'warn')   { $clrWarn  }
                           else                           { $clrMuted }
                    & $addLine $ln $col
                }
            }
        }

        $eProg.Style = [System.Windows.Forms.ProgressBarStyle]::Continuous
        if ($exitCode -eq 0 -and $outExists) {
            $eProg.Value          = 100
            & $addLine '' $clrText
            & $addLine "Done: $($st.OutPath)" $clrSuccess
            $eStatusLbl.Text      = "Export completed."
            $eStatusLbl.ForeColor = $clrSuccess
            $eOpenBtn.Visible     = $true
            $eOpenBtn.Add_Click({ Start-Process -FilePath $st.OutPath })
        }
        else {
            $eProg.Value          = 0
            & $addLine '' $clrText
            & $addLine "Export failed (exit code $exitCode)." $clrError
            $eStatusLbl.Text      = "Export failed (exit code $exitCode)."
            $eStatusLbl.ForeColor = $clrError
        }
        $eCloseBtn.Enabled = $true
    })

    # ── Start on Shown ───────────────────────────────────────────────────────
    $eForm.Add_Shown({
        $pandocExe = Get-PandocExecutablePath
        if (-not $pandocExe) {
            & $addLine 'Pandoc not found.' $clrError
            $eStatusLbl.Text      = 'Pandoc not found.'
            $eStatusLbl.ForeColor = $clrError
            $eProg.Style          = [System.Windows.Forms.ProgressBarStyle]::Continuous
            $eCloseBtn.Enabled    = $true
            return
        }

        $outStem = [System.IO.Path]::GetFileNameWithoutExtension($fi.Name)
        $outPath = Join-Path $fi.DirectoryName "$outStem$selectedOutputExt"
        if (Test-Path -LiteralPath $outPath -ErrorAction SilentlyContinue) {
            $ts      = Get-Date -Format 'yyyy-MM-dd_HH-mm-ss'
            $outPath = Join-Path $fi.DirectoryName "${outStem}_${ts}$selectedOutputExt"
        }
        $st.OutPath = $outPath
        $st.ErrFile = [System.IO.Path]::GetTempFileName()

        $pandocArgs = @($fi.FullName, '--from', 'markdown-yaml_metadata_block')
        if ($selectedPandocFmt -eq 'pdf') {
            $pdfEngine = Get-PreferredPdfEnginePath
            if ($pdfEngine) { $pandocArgs += @('--pdf-engine', $pdfEngine) }
        }
        else { $pandocArgs += @('-t', $selectedPandocFmt) }
        $pandocArgs += @('-o', $outPath)
        $pandocArgString = ConvertTo-ProcessArgumentString -Arguments $pandocArgs

        & $addLine "Pandoc : $pandocExe" $clrMuted
        & $addLine "Input  : $($fi.FullName)" $clrMuted
        & $addLine "Output : $outPath" $clrMuted
        & $addLine "Args   : $pandocArgString" $clrMuted
        & $addLine '' $clrText
        $eStatusLbl.Text = "Exporting..."

        try {
            $st.Proc = Start-Process -FilePath $pandocExe `
                -ArgumentList $pandocArgString `
                -PassThru -WindowStyle Hidden -RedirectStandardError $st.ErrFile -ErrorAction Stop
            $eTimer.Start()
        }
        catch {
            & $addLine "Could not start pandoc: $($_.Exception.Message)" $clrError
            $eStatusLbl.Text      = 'Could not start pandoc.'
            $eStatusLbl.ForeColor = $clrError
            $eProg.Style          = [System.Windows.Forms.ProgressBarStyle]::Continuous
            $eCloseBtn.Enabled    = $true
        }
    })

    $eForm.Add_FormClosing({
        $eTimer.Stop()
        $eTimer.Dispose()
    })

    $null = $eForm.ShowDialog()
}

# ---------------------------------------------------------------------------
# Show-TreeExportWindow
#   Exports every file in $Files to the chosen format via Pandoc.
#   Files are processed sequentially; output lands next to each source file.
# ---------------------------------------------------------------------------
function Show-TreeExportWindow {
    param(
        [System.IO.FileInfo[]]$Files,
        [string]$PandocFmt,
        [string]$OutputExt,
        [string]$FmtLabel
    )

    if (-not $Files -or $Files.Count -eq 0) {
        [System.Windows.Forms.MessageBox]::Show(
            "No files to export. Scan a folder first.",
            "Tree export", 0, 48) | Out-Null
        return
    }

    $selectedPandocFmt = $PandocFmt
    $selectedOutputExt = $OutputExt

    $total = $Files.Count

    # ── Window ───────────────────────────────────────────────────────────────
    $tForm                 = New-Object System.Windows.Forms.Form
    $tForm.Text            = "Export tree - $FmtLabel  ($total files)"
    $tForm.ClientSize      = New-Object System.Drawing.Size(720, 500)
    $tForm.StartPosition   = 'CenterParent'
    $tForm.FormBorderStyle = 'FixedDialog'
    $tForm.MaximizeBox     = $false
    $tForm.MinimizeBox     = $false
    $tForm.BackColor       = $clrBg
    $tForm.Font            = $fontMain

    $tTitleLbl           = New-Object System.Windows.Forms.Label
    $tTitleLbl.Text      = "Export tree to $FmtLabel"
    $tTitleLbl.Location  = New-Object System.Drawing.Point(16, 14)
    $tTitleLbl.Size      = New-Object System.Drawing.Size(688, 26)
    $tTitleLbl.ForeColor = $clrAccent
    $tTitleLbl.Font      = New-Object System.Drawing.Font("Segoe UI", 12, [System.Drawing.FontStyle]::Bold)
    $tForm.Controls.Add($tTitleLbl)

    $tCountLbl           = New-Object System.Windows.Forms.Label
    $tCountLbl.Text      = "0 / $total files processed"
    $tCountLbl.Location  = New-Object System.Drawing.Point(16, 44)
    $tCountLbl.Size      = New-Object System.Drawing.Size(688, 18)
    $tCountLbl.ForeColor = $clrMuted
    $tForm.Controls.Add($tCountLbl)

    $tSep           = New-Object System.Windows.Forms.Label
    $tSep.Location  = New-Object System.Drawing.Point(0, 70)
    $tSep.Size      = New-Object System.Drawing.Size(720, 1)
    $tSep.BackColor = $clrBorder
    $tForm.Controls.Add($tSep)

    $tRtb             = New-Object System.Windows.Forms.RichTextBox
    $tRtb.Location    = New-Object System.Drawing.Point(16, 78)
    $tRtb.Size        = New-Object System.Drawing.Size(688, 330)
    $tRtb.BackColor   = $clrInput
    $tRtb.ForeColor   = $clrText
    $tRtb.Font        = New-Object System.Drawing.Font("Consolas", 9)
    $tRtb.ReadOnly    = $true
    $tRtb.BorderStyle = [System.Windows.Forms.BorderStyle]::None
    $tRtb.ScrollBars  = [System.Windows.Forms.RichTextBoxScrollBars]::Vertical
    $tRtb.WordWrap    = $false
    $tForm.Controls.Add($tRtb)

    $tProg         = New-Object System.Windows.Forms.ProgressBar
    $tProg.Location = New-Object System.Drawing.Point(16, 418)
    $tProg.Size     = New-Object System.Drawing.Size(688, 16)
    $tProg.Minimum  = 0
    $tProg.Maximum  = 100
    $tProg.Value    = 0
    $tForm.Controls.Add($tProg)

    $tStatusLbl           = New-Object System.Windows.Forms.Label
    $tStatusLbl.Text      = "Waiting..."
    $tStatusLbl.Location  = New-Object System.Drawing.Point(16, 442)
    $tStatusLbl.Size      = New-Object System.Drawing.Size(560, 22)
    $tStatusLbl.ForeColor = $clrMuted
    $tForm.Controls.Add($tStatusLbl)

    $tCloseBtn         = Get-StyledButton "Close" 614 440 92 28 $clrCard $clrMuted
    $tCloseBtn.Enabled = $false
    $tForm.Controls.Add($tCloseBtn)
    $tCloseBtn.Add_Click({ $tForm.Close() })

    # ── Helper: coloured line ────────────────────────────────────────────────
    $addLine = {
        param([string]$Text, [System.Drawing.Color]$Color)
        $tRtb.SelectionStart  = $tRtb.TextLength
        $tRtb.SelectionLength = 0
        $tRtb.SelectionColor  = $Color
        $tRtb.AppendText("$Text`n")
        $tRtb.ScrollToCaret()
    }

    # ── Mutable state ────────────────────────────────────────────────────────
    $st = @{
        Files   = $Files
        Index   = 0
        Proc    = $null
        ErrFile = ''
        CurOut  = ''
        Errors  = 0
        Done    = $false
    }

    # ── Timer: sequential file processor ────────────────────────────────────
    $tTimer          = New-Object System.Windows.Forms.Timer
    $tTimer.Interval = 250
    $tTimer.Add_Tick({
        # Process completed file
        if ($null -ne $st.Proc -and $st.Proc.HasExited) {
            $errLines = $null
            if ($st.ErrFile -and (Test-Path -LiteralPath $st.ErrFile -ErrorAction SilentlyContinue)) {
                $errLines = Get-Content -LiteralPath $st.ErrFile -ErrorAction SilentlyContinue
                Remove-Item -LiteralPath $st.ErrFile -Force -ErrorAction SilentlyContinue
            }
            $null = $st.Proc.WaitForExit(3000)
            $exitCode = try { [int]$st.Proc.ExitCode } catch { -1 }
            $outExists = Wait-ForOutputFile -Path $st.CurOut
            if ($exitCode -eq 0 -and $outExists) {
                & $addLine "  OK   $($st.CurOut)" $clrSuccess
            }
            else {
                & $addLine "  FOUT (exit $exitCode)  $($st.CurOut)" $clrError
                if ($errLines) {
                    foreach ($ln in $errLines) {
                        if ($ln.Trim()) { & $addLine "       $ln" $clrMuted }
                    }
                }
                $st.Errors++
            }
            $st.Index++
            $st.Proc         = $null
            $tProg.Value     = [int]($st.Index * 100 / $total)
            $tCountLbl.Text  = "$($st.Index) / $total files processed"
        }

        # Start next file
        if ($null -eq $st.Proc -and $st.Index -lt $st.Files.Count) {
            $f       = $st.Files[$st.Index]
            $outStem = [System.IO.Path]::GetFileNameWithoutExtension($f.Name)
            $outPath = Join-Path $f.DirectoryName "$outStem$selectedOutputExt"
            if (Test-Path -LiteralPath $outPath -ErrorAction SilentlyContinue) {
                $ts      = Get-Date -Format 'yyyy-MM-dd_HH-mm-ss'
                $outPath = Join-Path $f.DirectoryName "${outStem}_${ts}$selectedOutputExt"
            }
            $st.CurOut  = $outPath
            $st.ErrFile = [System.IO.Path]::GetTempFileName()
            $pandocExe = Get-PandocExecutablePath
            if (-not $pandocExe) {
                & $addLine '  Pandoc not found.' $clrError
                $st.Errors++
                $st.Index++
                $st.Proc = $null
                return
            }
            $pandocArgs = @($f.FullName, '--from', 'markdown-yaml_metadata_block')
            if ($selectedPandocFmt -eq 'pdf') {
                $pdfEngine = Get-PreferredPdfEnginePath
                if ($pdfEngine) { $pandocArgs += @('--pdf-engine', $pdfEngine) }
            }
            else { $pandocArgs += @('-t', $selectedPandocFmt) }
            $pandocArgs += @('-o', $outPath)
            $pandocArgString = ConvertTo-ProcessArgumentString -Arguments $pandocArgs
            & $addLine "[$($st.Index + 1)/$total]  $($f.Name)" $clrText
            $tStatusLbl.Text = "Running: $($f.Name)"
            try {
                $st.Proc = Start-Process -FilePath $pandocExe `
                    -ArgumentList $pandocArgString `
                    -PassThru -WindowStyle Hidden -RedirectStandardError $st.ErrFile -ErrorAction Stop
            }
            catch {
                & $addLine "  Could not start pandoc: $($_.Exception.Message)" $clrError
                $st.Errors++
                $st.Index++
                $st.Proc = $null
            }
        }

        # All files done
        if ($null -eq $st.Proc -and $st.Index -ge $st.Files.Count -and -not $st.Done) {
            $st.Done    = $true
            $tTimer.Stop()
            $tProg.Value = 100
            $ok          = $st.Index - $st.Errors
            & $addLine '' $clrText
            & $addLine "Done - $ok / $total succeeded, $($st.Errors) error(s)." $(if ($st.Errors -eq 0) { $clrSuccess } else { $clrWarn })
            $tStatusLbl.Text      = "Done: $ok / $total succeeded."
            $tStatusLbl.ForeColor = if ($st.Errors -eq 0) { $clrSuccess } else { $clrWarn }
            $tCloseBtn.Enabled    = $true
        }
    })

    # ── Start on Shown ───────────────────────────────────────────────────────
    $tForm.Add_Shown({
        & $addLine "Exporting to $FmtLabel - $total files" $clrAccent
        & $addLine '' $clrText
        $tStatusLbl.Text = "Starting..."
        $tTimer.Start()
    })

    $tForm.Add_FormClosing({
        $tTimer.Stop()
        $tTimer.Dispose()
    })

    $null = $tForm.ShowDialog()
}

# ---------------------------------------------------------------------------
# Convert-InlineMarkdown
#   Converts inline markdown (bold, italic, code, links, etc.) to HTML.
#   Protects inline code spans from HTML-encoding before other transforms.
# ---------------------------------------------------------------------------
function Convert-InlineMarkdown {
    param([string]$Text)

    if ([string]::IsNullOrEmpty($Text)) { return '' }

    # Step 1 – extract inline code spans to protect them from further processing
    $codeSlots = [System.Collections.ArrayList]::new()
    $codeRegex = [regex]'`([^`]+)`'
    $m = $codeRegex.Match($Text)
    while ($m.Success) {
        $null = $codeSlots.Add($m.Groups[1].Value)
        $ph   = "XCODEX$($codeSlots.Count - 1)XCODEX"
        $Text = $Text.Substring(0, $m.Index) + $ph + $Text.Substring($m.Index + $m.Length)
        $m    = $codeRegex.Match($Text)
    }

    # Step 2 – HTML-encode the remaining text
    $r = $Text.Replace('&','&amp;').Replace('<','&lt;').Replace('>','&gt;')

    # Step 3 – apply inline markdown
    $r = [regex]::Replace($r, '\*\*\*(.+?)\*\*\*',          '<strong><em>$1</em></strong>')
    $r = [regex]::Replace($r, '\*\*(.+?)\*\*',              '<strong>$1</strong>')
    $r = [regex]::Replace($r, '__(.+?)__',                   '<strong>$1</strong>')
    $r = [regex]::Replace($r, '\*([^*\r\n]+)\*',            '<em>$1</em>')
    $r = [regex]::Replace($r, '(?<![A-Za-z0-9])_([^_\r\n]+)_(?![A-Za-z0-9])', '<em>$1</em>')
    $r = [regex]::Replace($r, '~~(.+?)~~',                   '<del>$1</del>')
    $r = [regex]::Replace($r, '!\[([^\]]*)\]\(([^)]+)\)', {
        param($match)

        $altText = Convert-HtmlAttributeValue $match.Groups[1].Value
        $src     = Convert-MarkdownUrlToHtmlAttribute $match.Groups[2].Value

        if ([string]::IsNullOrWhiteSpace($src)) {
            return $match.Value
        }

        return "<img src=`"$src`" alt=`"$altText`" style=`"max-width:100%`">"
    })
    $r = [regex]::Replace($r, '\[([^\]]+)\]\(([^)]+)\)', {
        param($match)

        $href = Convert-MarkdownUrlToHtmlAttribute $match.Groups[2].Value
        if ([string]::IsNullOrWhiteSpace($href)) {
            return $match.Groups[1].Value
        }

        return "<a href=`"$href`">$($match.Groups[1].Value)</a>"
    })

    # Step 4 – restore inline code spans
    for ($ci = 0; $ci -lt $codeSlots.Count; $ci++) {
        $enc = $codeSlots[$ci].Replace('&','&amp;').Replace('<','&lt;').Replace('>','&gt;')
        $r   = $r.Replace("XCODEX${ci}XCODEX", "<code>$enc</code>")
    }

    return $r
}

# ---------------------------------------------------------------------------
# ConvertTo-MarkdownHtml
#   Converts a Markdown string to a full HTML document with a dark CSS theme.
# ---------------------------------------------------------------------------
function Convert-HtmlAttributeValue {
    param([AllowNull()][string]$Value)

    if ($null -eq $Value) { return '' }

    return $Value.Replace('&', '&amp;').Replace('<', '&lt;').Replace('>', '&gt;').Replace('"', '&quot;')
}

# ---------------------------------------------------------------------------
# Convert-MarkdownUrlToHtmlAttribute
#   Encodes URLs for HTML attributes and blocks unsafe schemes.
# ---------------------------------------------------------------------------
function Convert-MarkdownUrlToHtmlAttribute {
    param([AllowNull()][string]$Url)

    if ([string]::IsNullOrWhiteSpace($Url)) { return '' }

    $trimmedUrl = $Url.Trim()
    $colonIndex = $trimmedUrl.IndexOf(':')

    if ($colonIndex -gt 0) {
        $scheme = $trimmedUrl.Substring(0, $colonIndex)
        if ($scheme -match '^[A-Za-z][A-Za-z0-9+\.-]*$' -and $scheme -notin @('http', 'https', 'mailto', 'file')) {
            return ''
        }
    }

    return Convert-HtmlAttributeValue $trimmedUrl
}

# ---------------------------------------------------------------------------
# ConvertTo-MarkdownHtml
#   Converts a Markdown string to a full HTML document with a dark CSS theme.
# ---------------------------------------------------------------------------
function ConvertTo-MarkdownHtml {
    param(
        [string]$Markdown,
        [string]$DocumentBasePath = ''
    )
    $css = @'
* { box-sizing:border-box; margin:0; padding:0; }
body {
    background:#1E1E2E; color:#CDD6F4;
    font-family:"Segoe UI",Tahoma,sans-serif;
    font-size:14px; line-height:1.75;
    padding:28px 36px; max-width:1100px;
}
h1,h2,h3,h4,h5,h6 {
    color:#89B4FA; margin:1.4em 0 0.4em;
    border-bottom:1px solid #3D3D5C; padding-bottom:0.25em;
}
h1{font-size:2em} h2{font-size:1.6em} h3{font-size:1.3em}
h4{font-size:1.1em} h5{font-size:1em} h6{font-size:0.9em}
p  { margin:0.7em 0; }
a  { color:#74C7EC; text-decoration:none; }
a:hover { text-decoration:underline; }
strong { color:#CDD6F4; font-weight:bold; }
em     { color:#B4BEFE; font-style:italic; }
del    { color:#6C7086; }
code {
    background:#313145; color:#F38BA8;
    padding:2px 6px; border-radius:3px;
    font-family:Consolas,monospace; font-size:0.88em;
}
pre {
    background:#181825; border:1px solid #3D3D5C;
    border-radius:6px; padding:16px; margin:1em 0;
    overflow-x:auto;
}
pre code { background:none; padding:0; color:#A6E3A1; font-size:0.9em; }
blockquote {
    border-left:4px solid #0078D4; margin:1em 0;
    padding:6px 16px; color:#A6ADC8;
    background:#232334; border-radius:0 4px 4px 0;
}
table { border-collapse:collapse; width:100%; margin:1em 0; }
th {
    background:#313145; color:#89B4FA;
    padding:8px 14px; border:1px solid #3D3D5C; text-align:left;
}
td { padding:8px 14px; border:1px solid #3D3D5C; }
tr:nth-child(even) { background:#232334; }
tr:hover           { background:#2A2A45; }
hr { border:none; border-top:1px solid #3D3D5C; margin:1.6em 0; }
ul,ol { padding-left:1.8em; margin:0.5em 0; }
li    { margin:0.25em 0; }
img   { max-width:100%; border-radius:4px; margin:0.5em 0; }
'@

    $baseHref = ''
    if (-not [string]::IsNullOrWhiteSpace($DocumentBasePath)) {
        try {
            $resolvedBasePath = (Resolve-Path -LiteralPath $DocumentBasePath -ErrorAction Stop).Path
            if ($resolvedBasePath[-1] -ne [System.IO.Path]::DirectorySeparatorChar) {
                $resolvedBasePath += [System.IO.Path]::DirectorySeparatorChar
            }

            $baseUri  = [System.Uri]$resolvedBasePath
            $baseHref = "<base href='$([System.Security.SecurityElement]::Escape($baseUri.AbsoluteUri))'>"
        }
        catch {
            $baseHref = ''
        }
    }

    $header = "<!DOCTYPE html><html><head><meta charset='utf-8'>" +
              "<meta http-equiv='X-UA-Compatible' content='IE=edge'>" +
              $baseHref +
              "<style>$css</style></head><body>"

    $lines  = ($Markdown -replace '\r\n',"`n" -replace '\r',"`n") -split "`n"
    $out    = [System.Text.StringBuilder]::new()
    $null   = $out.Append($header)

    $inFence  = $false
    $fenceBuf = [System.Text.StringBuilder]::new()
    $inList   = $false
    $listIsOl = $false
    $inTable  = $false
    $paraBuf  = [System.Collections.ArrayList]::new()

    $flushPara = {
        if ($paraBuf.Count -gt 0) {
            $txt = ($paraBuf -join ' ').Trim()
            if ($txt) { $null = $out.Append("<p>$(Convert-InlineMarkdown $txt)</p>") }
            $paraBuf.Clear() | Out-Null
        }
    }
    $closeList = {
        if ($inList) {
            $null   = $out.Append($(if ($listIsOl) { '</ol>' } else { '</ul>' }))
            $inList = $false
        }
    }
    $closeTable = {
        if ($inTable) {
            $null    = $out.Append('</tbody></table>')
            $inTable = $false
        }
    }

    $i = 0
    while ($i -lt $lines.Count) {
        $line = $lines[$i]
        $i++

        # ── Fenced code block (``` or ~~~) ──────────────────────────────────
        if ($line -match '^(`{3,}|~{3,})') {
            if ($inFence) {
                $enc  = $fenceBuf.ToString().TrimEnd("`n").Replace('&','&amp;').Replace('<','&lt;').Replace('>','&gt;')
                $null = $out.Append("<pre><code>$enc</code></pre>")
                $fenceBuf.Clear() | Out-Null
                $inFence = $false
            }
            else {
                & $flushPara; & $closeList; & $closeTable
                $inFence = $true
            }
            continue
        }

        if ($inFence) {
            $null = $fenceBuf.AppendLine($line)
            continue
        }

        # ── Empty line ───────────────────────────────────────────────────────
        if ($line.Trim() -eq '') {
            & $flushPara; & $closeList; & $closeTable
            continue
        }

        # ── ATX Headers (# to ######) ────────────────────────────────────────
        if ($line -match '^(#{1,6})\s+(.+?)(\s+#+)?$') {
            & $flushPara; & $closeList; & $closeTable
            $lvl  = $Matches[1].Length
            $txt  = Convert-InlineMarkdown $Matches[2].Trim()
            $null = $out.Append("<h$lvl>$txt</h$lvl>")
            continue
        }

        # ── Setext H1 / H2 (next line is === or ---) ─────────────────────────
        if ($i -lt $lines.Count) {
            if ($lines[$i] -match '^=+\s*$') {
                & $flushPara; & $closeList; & $closeTable
                $null = $out.Append("<h1>$(Convert-InlineMarkdown $line.Trim())</h1>")
                $i++
                continue
            }
            if ($lines[$i] -match '^-+\s*$' -and $line.Trim() -ne '' -and $line -notmatch '^[-*+]\s') {
                & $flushPara; & $closeList; & $closeTable
                $null = $out.Append("<h2>$(Convert-InlineMarkdown $line.Trim())</h2>")
                $i++
                continue
            }
        }

        # ── Horizontal Rule ──────────────────────────────────────────────────
        if ($line -match '^\s*(---+|\*\*\*+|___+)\s*$') {
            & $flushPara; & $closeList; & $closeTable
            $null = $out.Append('<hr>')
            continue
        }

        # ── Blockquote ───────────────────────────────────────────────────────
        if ($line -match '^>\s?(.*)$') {
            & $flushPara; & $closeList; & $closeTable
            $null = $out.Append("<blockquote><p>$(Convert-InlineMarkdown $Matches[1])</p></blockquote>")
            continue
        }

        # ── Table ────────────────────────────────────────────────────────────
        if ($line -match '^\|.+\|') {
            $cells = $line -split '\|' | Where-Object { $_ -ne '' } | ForEach-Object { $_.Trim() }
            $isSep = ($cells | Where-Object { $_ -notmatch '^[\s:|-]+$' } | Measure-Object).Count -eq 0

            if ($isSep) { continue }

            & $flushPara; & $closeList

            if (-not $inTable) {
                $nextIsSep = ($i -lt $lines.Count -and $lines[$i] -match '^\|[\s:|-]+\|')
                if ($nextIsSep) {
                    $null = $out.Append('<table><thead><tr>')
                    foreach ($c in $cells) { $null = $out.Append("<th>$(Convert-InlineMarkdown $c)</th>") }
                    $null = $out.Append('</tr></thead><tbody>')
                    $i++
                }
                else {
                    $null = $out.Append('<table><tbody><tr>')
                    foreach ($c in $cells) { $null = $out.Append("<td>$(Convert-InlineMarkdown $c)</td>") }
                    $null = $out.Append('</tr>')
                }
                $inTable = $true
            }
            else {
                $null = $out.Append('<tr>')
                foreach ($c in $cells) { $null = $out.Append("<td>$(Convert-InlineMarkdown $c)</td>") }
                $null = $out.Append('</tr>')
            }
            continue
        }
        elseif ($inTable) {
            & $closeTable
        }

        # ── Unordered list ───────────────────────────────────────────────────
        if ($line -match '^(\s*)[-*+]\s+(.+)$') {
            & $flushPara
            if ($inList -and $listIsOl) { & $closeList }
            if (-not $inList) {
                $null     = $out.Append('<ul>')
                $inList   = $true
                $listIsOl = $false
            }
            $null = $out.Append("<li>$(Convert-InlineMarkdown $Matches[2])</li>")
            continue
        }

        # ── Ordered list ─────────────────────────────────────────────────────
        if ($line -match '^\s*\d+\.\s+(.+)$') {
            & $flushPara
            if ($inList -and -not $listIsOl) { & $closeList }
            if (-not $inList) {
                $null     = $out.Append('<ol>')
                $inList   = $true
                $listIsOl = $true
            }
            $null = $out.Append("<li>$(Convert-InlineMarkdown $Matches[1])</li>")
            continue
        }

        # ── Regular text → accumulate into paragraph ─────────────────────────
        & $closeList; & $closeTable
        $null = $paraBuf.Add($line)
    }

    & $flushPara
    & $closeList
    & $closeTable
    if ($inFence) {
        $enc  = $fenceBuf.ToString().Replace('&','&amp;').Replace('<','&lt;').Replace('>','&gt;')
        $null = $out.Append("<pre><code>$enc</code></pre>")
    }

    $null = $out.Append('</body></html>')
    return $out.ToString()
}

# ---------------------------------------------------------------------------
# Build-Tree
#   Populates the TreeView from a list of FileInfo objects, organised into
#   sub-nodes that mirror the folder hierarchy under $BasePath.
# ---------------------------------------------------------------------------
function Build-Tree {
    param(
        [System.IO.FileInfo[]]$Files,
        [string]$BasePath
    )

    $treeView.BeginUpdate()
    $treeView.Nodes.Clear()

    if (-not $Files -or $Files.Count -eq 0) {
        $treeView.EndUpdate()
        return
    }

    $baseName = [System.IO.Path]::GetFileName($BasePath.TrimEnd('\','/'))
    if ([string]::IsNullOrWhiteSpace($baseName)) { $baseName = $BasePath }

    $rootNode           = New-Object System.Windows.Forms.TreeNode($baseName)
    $rootNode.ForeColor = $clrAccent
    $rootNode.NodeFont  = $fontBold

    foreach ($file in $Files) {
        $relPath = $file.FullName.Substring($BasePath.Length).TrimStart('\','/')
        $parts   = $relPath -split '[/\\]'
        $curNode = $rootNode

        for ($j = 0; $j -lt ($parts.Count - 1); $j++) {
            $seg   = $parts[$j]
            $child = $curNode.Nodes | Where-Object { $_.Text -eq $seg } | Select-Object -First 1
            if ($null -eq $child) {
                $fn           = New-Object System.Windows.Forms.TreeNode("  $seg")
                $fn.ForeColor = $clrFolder
                $fn.NodeFont  = $fontBold
                $null         = $curNode.Nodes.Add($fn)
                $curNode      = $fn
            }
            else {
                $curNode = $child
            }
        }

        $fileNode           = New-Object System.Windows.Forms.TreeNode("  $($file.Name)")
        $fileNode.Tag       = $file.FullName
        $fileNode.ForeColor = $clrFile
        $null               = $curNode.Nodes.Add($fileNode)
    }

    $null = $treeView.Nodes.Add($rootNode)
    $rootNode.ExpandAll()
    $treeView.EndUpdate()
}

# ---------------------------------------------------------------------------
# Invoke-MarkdownFolderScan
#   Discovers all .md files under $FolderPath and rebuilds the tree.
# ---------------------------------------------------------------------------
function Invoke-MarkdownFolderScan {
    param([string]$FolderPath)

    $FolderPath = $FolderPath.Trim().Trim('"')

    if ([string]::IsNullOrWhiteSpace($FolderPath) -or
        -not (Test-Path -LiteralPath $FolderPath -PathType Container)) {
        Write-StatusLabel $statusLabel "Folder not found: $FolderPath" 'fail'
        return
    }

    $folderTextBox.Text = $FolderPath
    $script:basePath    = $FolderPath

    Write-StatusLabel $statusLabel "Scanning $FolderPath ..." 'warn'
    $form.Refresh()

    $script:allMdFiles = @(
        Get-ChildItem -LiteralPath $FolderPath -Filter '*.md' -Recurse -File -ErrorAction SilentlyContinue |
        Sort-Object FullName
    )

    Build-Tree -Files $script:allMdFiles -BasePath $FolderPath

    $count = $script:allMdFiles.Count
    $state = if ($count -gt 0) { 'ok' } else { 'warn' }
    Write-StatusLabel $statusLabel "Found $count .md file(s) in: $FolderPath" $state
    Sync-DependencyUi
}

# ---------------------------------------------------------------------------
# Open-MarkdownFile
#   Reads a .md file, converts it to HTML, writes a temp file and navigates
#   the WebBrowser control to it for reliable rendering.
# ---------------------------------------------------------------------------
function Open-MarkdownFile {
    param([string]$FilePath)

    if ([string]::IsNullOrWhiteSpace($FilePath) -or
        -not (Test-Path -LiteralPath $FilePath -PathType Leaf)) {
        Write-StatusLabel $statusLabel "File not found: $FilePath" 'fail'
        return
    }

    try {
        $fi  = Get-Item -LiteralPath $FilePath -ErrorAction Stop
        $raw = Get-Content -LiteralPath $FilePath -Raw -Encoding UTF8 -ErrorAction Stop
        if ($null -eq $raw) { $raw = '' }
        $htmlContent = ConvertTo-MarkdownHtml -Markdown $raw -DocumentBasePath $fi.DirectoryName

        if ($script:tempHtmlFile -and (Test-Path -LiteralPath $script:tempHtmlFile -ErrorAction SilentlyContinue)) {
            Remove-Item -LiteralPath $script:tempHtmlFile -Force -ErrorAction SilentlyContinue
        }

        $script:tempHtmlFile = [System.IO.Path]::Combine(
            [System.IO.Path]::GetTempPath(), "MDReader_$(Get-Random).html")
        [System.IO.File]::WriteAllText($script:tempHtmlFile, $htmlContent, [System.Text.Encoding]::UTF8)

        $webBrowser.Navigate("file:///$($script:tempHtmlFile.Replace('\','/'))")

        $sizeKb                  = [math]::Round($fi.Length / 1KB, 1)
        $fileInfoLabel.Text      = "  $($fi.Name)   |   $sizeKb KB   |   Modified: $($fi.LastWriteTime.ToString('yyyy-MM-dd HH:mm'))   |   $($fi.DirectoryName)"
        $fileInfoLabel.ForeColor = $clrText
        $script:currentFile      = $FilePath
        Sync-DependencyUi
        Write-StatusLabel $statusLabel "Opened: $($fi.Name)" 'ok'
    }
    catch {
        Write-StatusLabel $statusLabel "Error opening file: $($_.Exception.Message)" 'fail'
    }
}

#region ── Form ───────────────────────────────────────────────────────────────
# ---------------------------------------------------------------------------
# Get-CommonDropBasePath
#   Returns the deepest shared parent folder for the dropped files.
# ---------------------------------------------------------------------------
function Get-CommonDropBasePath {
    param([string[]]$Paths)

    if (-not $Paths -or $Paths.Count -eq 0) { return '' }

    $commonBase = [System.IO.Path]::GetDirectoryName($Paths[0])
    if ([string]::IsNullOrWhiteSpace($commonBase) -or $Paths.Count -eq 1) { return $commonBase }

    foreach ($path in $Paths[1..($Paths.Count - 1)]) {
        while (-not [string]::IsNullOrWhiteSpace($commonBase)) {
            $normalizedBase = $commonBase.TrimEnd('\')
            $basePrefix     = "$normalizedBase\"
            if ($path.Equals($normalizedBase, [System.StringComparison]::OrdinalIgnoreCase) -or
                $path.StartsWith($basePrefix, [System.StringComparison]::OrdinalIgnoreCase)) {
                break
            }

            $parent = [System.IO.Path]::GetDirectoryName($commonBase.TrimEnd('\'))
            if ([string]::IsNullOrWhiteSpace($parent) -or $parent -eq $commonBase) {
                break
            }

            $commonBase = $parent
        }
    }

    return $commonBase
}

# ---------------------------------------------------------------------------
# Open-DroppedMarkdownSet
#   Loads dropped .md files into the tree and opens the first one.
# ---------------------------------------------------------------------------
function Open-DroppedMarkdownSet {
    param([string[]]$FilePaths)

    $mdFiles = @(
        foreach ($path in $FilePaths) {
            if ([string]::IsNullOrWhiteSpace($path)) { continue }
            if (([System.IO.Path]::GetExtension($path) -ieq '.md') -and (Test-Path -LiteralPath $path -PathType Leaf)) {
                Get-Item -LiteralPath $path
            }
        }
    ) | Sort-Object FullName -Unique

    if (-not $mdFiles -or $mdFiles.Count -eq 0) {
        Write-StatusLabel $statusLabel 'No valid .md files in the drop.' 'fail'
        return
    }

    $script:allMdFiles = @($mdFiles)
    $script:basePath   = Get-CommonDropBasePath -Paths $script:allMdFiles.FullName
    if ([string]::IsNullOrWhiteSpace($script:basePath)) {
        $script:basePath = $script:allMdFiles[0].DirectoryName
    }
    $folderTextBox.Text = $script:basePath
    Build-Tree -Files $script:allMdFiles -BasePath $script:basePath

    Sync-DependencyUi

    Open-MarkdownFile -FilePath $script:allMdFiles[0].FullName
    if ($script:allMdFiles.Count -gt 1) {
        Write-StatusLabel $statusLabel "Loaded $($script:allMdFiles.Count) dropped .md file(s)." 'ok'
    }
}
$form                 = New-Object System.Windows.Forms.Form
$form.Text            = "$GLB_ScriptTitel  |  v$GLB_scriptVersion  |  $GLB_ScriptUpdateDate"
$form.ClientSize      = New-Object System.Drawing.Size(1220, 824)
$form.StartPosition   = 'CenterScreen'
$form.FormBorderStyle = 'FixedSingle'
$form.MaximizeBox     = $false
$form.BackColor       = $clrBg
$form.Font            = $fontMain
#endregion

#region ── Toolbar ───────────────────────────────────────────────────────────
$toolPanel           = New-Object System.Windows.Forms.Panel
$toolPanel.Location  = New-Object System.Drawing.Point(16, 16)
$toolPanel.Size      = New-Object System.Drawing.Size(1188, 42)
$toolPanel.BackColor = $clrCard
$form.Controls.Add($toolPanel)

$folderLabel = Get-RowLabel "Folder:" 10 8 56 26
$toolPanel.Controls.Add($folderLabel)

$folderTextBox = Get-StyledTextBox 72 8 800 26
$toolPanel.Controls.Add($folderTextBox)

$browseButton = Get-StyledButton "Browse..." 878 7 82 28 $clrAccent ([System.Drawing.Color]::White)
$toolPanel.Controls.Add($browseButton)

$scanButton = Get-StyledButton "  Scan  " 966 7 88 28 $clrSuccess ([System.Drawing.Color]::Black) $fontBold
$toolPanel.Controls.Add($scanButton)

$pandocButton         = Get-StyledButton "Install dependencies" 1060 7 122 28 $clrWarn ([System.Drawing.Color]::Black)
$pandocButton.Visible = $false
$toolPanel.Controls.Add($pandocButton)
#endregion

#region ── Separator ─────────────────────────────────────────────────────────
$sep1           = New-Object System.Windows.Forms.Label
$sep1.Location  = New-Object System.Drawing.Point(0, 66)
$sep1.Size      = New-Object System.Drawing.Size(1220, 1)
$sep1.BackColor = $clrBorder
$form.Controls.Add($sep1)
#endregion

#region ── Left panel — file browser ─────────────────────────────────────────
$leftPanel           = New-Object System.Windows.Forms.Panel
$leftPanel.Location  = New-Object System.Drawing.Point(16, 74)
$leftPanel.Size      = New-Object System.Drawing.Size(288, 610)
$leftPanel.BackColor = $clrCard
$form.Controls.Add($leftPanel)

$treeTitleLabel           = New-Object System.Windows.Forms.Label
$treeTitleLabel.Text      = "MARKDOWN FILES"
$treeTitleLabel.Location  = New-Object System.Drawing.Point(10, 8)
$treeTitleLabel.Size      = New-Object System.Drawing.Size(268, 20)
$treeTitleLabel.ForeColor = $clrMuted
$treeTitleLabel.Font      = New-Object System.Drawing.Font("Segoe UI", 7.5, [System.Drawing.FontStyle]::Bold)
$leftPanel.Controls.Add($treeTitleLabel)

$searchBox           = Get-StyledTextBox 10 32 268 26
$searchBox.Font      = $fontMain
$leftPanel.Controls.Add($searchBox)

$searchPlaceholder   = "Search files..."
$searchBox.Text      = $searchPlaceholder
$searchBox.ForeColor = $clrMuted

$treeView               = New-Object System.Windows.Forms.TreeView
$treeView.Location      = New-Object System.Drawing.Point(10, 64)
$treeView.Size          = New-Object System.Drawing.Size(268, 536)
$treeView.BackColor     = $clrInput
$treeView.ForeColor     = $clrText
$treeView.Font          = $fontMain
$treeView.BorderStyle   = [System.Windows.Forms.BorderStyle]::None
$treeView.ShowLines     = $true
$treeView.ShowPlusMinus = $true
$treeView.ShowRootLines = $true
$treeView.HideSelection = $false
$treeView.Scrollable    = $true
$leftPanel.Controls.Add($treeView)
#endregion

#region ── Vertical separator ────────────────────────────────────────────────
$vsep           = New-Object System.Windows.Forms.Label
$vsep.Location  = New-Object System.Drawing.Point(310, 74)
$vsep.Size      = New-Object System.Drawing.Size(1, 610)
$vsep.BackColor = $clrBorder
$form.Controls.Add($vsep)
#endregion

#region ── Right panel — viewer ──────────────────────────────────────────────
$rightPanel           = New-Object System.Windows.Forms.Panel
$rightPanel.Location  = New-Object System.Drawing.Point(318, 74)
$rightPanel.Size      = New-Object System.Drawing.Size(886, 610)
$rightPanel.BackColor = $clrCard
$form.Controls.Add($rightPanel)

$viewerHeaderPanel           = New-Object System.Windows.Forms.Panel
$viewerHeaderPanel.Location  = New-Object System.Drawing.Point(0, 0)
$viewerHeaderPanel.Size      = New-Object System.Drawing.Size(886, 26)
$viewerHeaderPanel.BackColor = $clrInput
$rightPanel.Controls.Add($viewerHeaderPanel)

$fileInfoLabel           = New-Object System.Windows.Forms.Label
$fileInfoLabel.Text      = "  Drop a .md file here or select one from the tree to start reading."
$fileInfoLabel.Location  = New-Object System.Drawing.Point(0, 0)
$fileInfoLabel.Size      = New-Object System.Drawing.Size(280, 26)
$fileInfoLabel.ForeColor = $clrMuted
$fileInfoLabel.Font      = $fontMain
$fileInfoLabel.BackColor = $clrInput
$fileInfoLabel.TextAlign = [System.Drawing.ContentAlignment]::MiddleLeft
$viewerHeaderPanel.Controls.Add($fileInfoLabel)

# Background behind the export buttons
$exportBg           = New-Object System.Windows.Forms.Label
$exportBg.Location  = New-Object System.Drawing.Point(280, 0)
$exportBg.Size      = New-Object System.Drawing.Size(606, 26)
$exportBg.BackColor = $clrInput
$viewerHeaderPanel.Controls.Add($exportBg)

$filePdfBtn         = Get-StyledButton "File to PDF"   284 1 120 24 $clrError  ([System.Drawing.Color]::White)
$filePdfBtn.Visible = $false
$filePdfBtn.Enabled = $false
$viewerHeaderPanel.Controls.Add($filePdfBtn)

$fileExpBtn         = Get-StyledButton "File export..."  408 1 120 24 $clrAccent ([System.Drawing.Color]::White)
$fileExpBtn.Visible = $false
$fileExpBtn.Enabled = $false
$viewerHeaderPanel.Controls.Add($fileExpBtn)

$treePdfBtn         = Get-StyledButton "Tree to PDF"   532 1 120 24 $clrError  ([System.Drawing.Color]::White)
$treePdfBtn.Visible = $false
$treePdfBtn.Enabled = $false
$viewerHeaderPanel.Controls.Add($treePdfBtn)

$treeExpBtn         = Get-StyledButton "Tree export..."  656 1 120 24 $clrAccent ([System.Drawing.Color]::White)
$treeExpBtn.Visible = $false
$treeExpBtn.Enabled = $false
$viewerHeaderPanel.Controls.Add($treeExpBtn)

$webBrowser                                = New-Object System.Windows.Forms.WebBrowser
$webBrowser.Location                       = New-Object System.Drawing.Point(0, 28)
$webBrowser.Size                           = New-Object System.Drawing.Size(886, 582)
$webBrowser.ScrollBarsEnabled              = $true
$webBrowser.IsWebBrowserContextMenuEnabled = $false
$webBrowser.AllowWebBrowserDrop            = $false
$rightPanel.Controls.Add($webBrowser)
$viewerHeaderPanel.BringToFront()
$fileInfoLabel.BringToFront()
$exportBg.BringToFront()
$filePdfBtn.BringToFront()
$fileExpBtn.BringToFront()
$treePdfBtn.BringToFront()
$treeExpBtn.BringToFront()

$welcomeMarkdown = @'
# Welcome to Markdown Reader

Use the toolbar at the top to browse to a folder containing `.md` files, then click **Scan**.

All Markdown files will appear in the tree on the left, organised by subfolder.

You can also **drag and drop** any `.md` file directly onto this window to open it instantly.

---

### Supported Markdown elements

| Element         | Syntax example          |
|-----------------|-------------------------|
| Headers         | `# H1`, `## H2`         |
| Bold            | `**bold**`              |
| Italic          | `*italic*`              |
| Inline code     | `` `code` ``            |
| Code block      | ` ```fence``` `         |
| Unordered list  | `- item`                |
| Ordered list    | `1. item`               |
| Blockquote      | `> quote`               |
| Table           | `| Col | Col |`         |
| Horizontal rule | `---`                   |
| Link            | `[text](url)`           |
| Strikethrough   | `~~text~~`              |

'@
$webBrowser.DocumentText = ConvertTo-MarkdownHtml -Markdown $welcomeMarkdown
#endregion

#region ── Bottom status bar ─────────────────────────────────────────────────
$sep2           = New-Object System.Windows.Forms.Label
$sep2.Location  = New-Object System.Drawing.Point(0, 692)
$sep2.Size      = New-Object System.Drawing.Size(1220, 1)
$sep2.BackColor = $clrBorder
$form.Controls.Add($sep2)

$statusLabel           = New-Object System.Windows.Forms.Label
$statusLabel.Location  = New-Object System.Drawing.Point(20, 700)
$statusLabel.Size      = New-Object System.Drawing.Size(1180, 22)
$statusLabel.ForeColor = $clrMuted
$statusLabel.Font      = $fontMain
$form.Controls.Add($statusLabel)
#endregion

#region ── Signature ─────────────────────────────────────────────────────────
$sep3           = New-Object System.Windows.Forms.Label
$sep3.Location  = New-Object System.Drawing.Point(0, 730)
$sep3.Size      = New-Object System.Drawing.Size(1220, 1)
$sep3.BackColor = $clrBorder
$form.Controls.Add($sep3)

$sigText = @"
╔════════════════════════════════════════════╗
║  ██ ██  WRITTEN DESIGNED BY DECOSTER.TECH  ║
║  █████                                      ║
╚══██ ██══════════════════════════════════════╝
    ██ ██ans            scripting@decoster.tech
"@
$sigLabel                              = New-Object System.Windows.Forms.Label
$sigLabel.Text                         = $sigText
$sigLabel.Location                     = New-Object System.Drawing.Point(20, 736)
$sigLabel.Size                         = New-Object System.Drawing.Size(1180, 78)
$sigLabel.Font                         = $fontSig
$sigLabel.ForeColor                    = $clrSig
$sigLabel.BackColor                    = $clrBg
$sigLabel.UseCompatibleTextRendering   = $true
$form.Controls.Add($sigLabel)
#endregion

#region ── Drag & Drop ───────────────────────────────────────────────────────
$script:dropHighlight = $false

$dragEnterHandler = {
    param($_src, $e)
    $null = $_src
    $files       = $e.Data.GetData([System.Windows.Forms.DataFormats]::FileDrop)
    $files       = @($files)
    $isValidDrop = ($files.Count -ge 1) -and (($files | Where-Object { [System.IO.Path]::GetExtension($_) -ine '.md' }).Count -eq 0)
    if ($isValidDrop) {
        $e.Effect                = [System.Windows.Forms.DragDropEffects]::Copy
        $script:dropHighlight    = $true
        $fileInfoLabel.BackColor = $clrAccent
    }
    else {
        $e.Effect = [System.Windows.Forms.DragDropEffects]::None
    }
}

$dragLeaveHandler = {
    $script:dropHighlight    = $false
    $fileInfoLabel.BackColor = $clrInput
}

$dragDropHandler = {
    param($_src, $e)
    $null = $_src
    $files = $e.Data.GetData([System.Windows.Forms.DataFormats]::FileDrop)
    if ($files -and $files.Count -ge 1) {
        $script:dropHighlight    = $false
        $fileInfoLabel.BackColor = $clrInput
        Open-DroppedMarkdownSet -FilePaths $files
    }
}

foreach ($target in @($form, $rightPanel, $viewerHeaderPanel, $fileInfoLabel)) {
    $target.AllowDrop = $true
    $target.Add_DragEnter($dragEnterHandler)
    $target.Add_DragLeave($dragLeaveHandler)
    $target.Add_DragDrop($dragDropHandler)
}
#endregion

#region ── Button events ─────────────────────────────────────────────────────
$browseButton.Add_Click({
    $dlg                    = New-Object System.Windows.Forms.FolderBrowserDialog
    $dlg.Description        = "Select the root folder containing Markdown files"
    $dlg.ShowNewFolderButton = $false
    if ($folderTextBox.Text -and (Test-Path $folderTextBox.Text -PathType Container)) {
        $dlg.SelectedPath = $folderTextBox.Text
    }
    if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
        $folderTextBox.Text = $dlg.SelectedPath
        Invoke-MarkdownFolderScan -FolderPath $dlg.SelectedPath
    }
})

$scanButton.Add_Click({
    Invoke-MarkdownFolderScan -FolderPath $folderTextBox.Text
})

$folderTextBox.Add_KeyDown({
    param($_src, $e)
    $null = $_src
    if ($e.KeyCode -eq [System.Windows.Forms.Keys]::Enter) {
        Invoke-MarkdownFolderScan -FolderPath $folderTextBox.Text
        $e.SuppressKeyPress = $true
    }
})

$pandocButton.Add_Click({
    $pandocInstallerPath = Get-AppAssetPath -FileName 'pandoc.msi'
    $wkhtmlInstallerPath = Get-AppAssetPath -FileName 'wkhtmltox.exe'
    $miktexInstallerPath = Get-AppAssetPath -FileName 'miktex.exe'
    Show-PandocInstallWindow -PandocMsiPath $pandocInstallerPath -WkhtmltoxExePath $wkhtmlInstallerPath -MiKTeXExePath $miktexInstallerPath
    Sync-DependencyUi
})
$filePdfBtn.Add_Click({
    if ($script:currentFile) {
        Show-ExportWindow -InputFile $script:currentFile -PandocFmt 'pdf' -OutputExt '.pdf' -FmtLabel 'PDF'
    }
})

$fileExpBtn.Add_Click({
    if ($script:currentFile) {
        $fmt = Show-FormatPicker -Title "Choose export format - file"
        if ($fmt) {
            Show-ExportWindow -InputFile $script:currentFile -PandocFmt $fmt.Fmt -OutputExt $fmt.Ext -FmtLabel $fmt.Label
        }
    }
})

$treePdfBtn.Add_Click({
    Show-TreeExportWindow -Files $script:allMdFiles -PandocFmt 'pdf' -OutputExt '.pdf' -FmtLabel 'PDF'
})

$treeExpBtn.Add_Click({
    $fmt = Show-FormatPicker -Title "Choose export format - full tree"
    if ($fmt) {
        Show-TreeExportWindow -Files $script:allMdFiles -PandocFmt $fmt.Fmt -OutputExt $fmt.Ext -FmtLabel $fmt.Label
    }
})
#endregion

#region ── TreeView events ───────────────────────────────────────────────────
$treeView.Add_NodeMouseClick({
    param($_src, $e)
    $null = $_src
    $node = $e.Node
    if ($null -ne $node -and $null -ne $node.Tag) {
        Open-MarkdownFile -FilePath $node.Tag
    }
})
#endregion

#region ── Search / filter events ────────────────────────────────────────────
$searchBox.Add_GotFocus({
    if ($searchBox.Text -eq $searchPlaceholder) {
        $searchBox.Text      = ''
        $searchBox.ForeColor = $clrText
    }
})

$searchBox.Add_LostFocus({
    if ($searchBox.Text.Trim() -eq '') {
        $searchBox.Text      = $searchPlaceholder
        $searchBox.ForeColor = $clrMuted
    }
})

$searchBox.Add_TextChanged({
    $query = $searchBox.Text.Trim()
    if ($query -eq $searchPlaceholder -or [string]::IsNullOrWhiteSpace($query)) {
        Build-Tree -Files $script:allMdFiles -BasePath $script:basePath
        return
    }
    if ($script:allMdFiles.Count -gt 0) {
        $pattern  = [System.Management.Automation.WildcardPattern]::new(
            "*$([System.Management.Automation.WildcardPattern]::Escape($query))*",
            [System.Management.Automation.WildcardOptions]::IgnoreCase
        )
        $filtered = @($script:allMdFiles | Where-Object { $pattern.IsMatch($_.Name) })
        Build-Tree -Files $filtered -BasePath $script:basePath
    }
})
#endregion

#region ── Form load & closing ───────────────────────────────────────────────
$form.Add_Load({
    Write-StatusLabel $statusLabel "Ready - browse to a folder and click Scan, or drop a .md file to start." 'info'
    Sync-DependencyUi
})

$form.Add_FormClosing({
    if ($script:tempHtmlFile -and (Test-Path -LiteralPath $script:tempHtmlFile -ErrorAction SilentlyContinue)) {
        Remove-Item -LiteralPath $script:tempHtmlFile -Force -ErrorAction SilentlyContinue
    }
})
#endregion

$null = $form.ShowDialog()
$form.Dispose()










