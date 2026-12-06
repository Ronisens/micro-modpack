# Micro Modpack popups, shown by sync.bat.
#   -Kind tailscale   Tailscale isn't installed. Exit 0 = launch, 1 = cancel.
#   -Kind cancelled   Player clicked Quit in packwiz; explains Modrinth's error.
#   -Kind syncfailed  Sync broke for another reason (download, Java).
#   -Kind tailscalelogin  Tailscale is installed but not signed in. Exit 0 = launch, 1 = cancel.
#   -Kind tailscaleservice  Tailscale's Windows service is stopped. Exit 0 = turn it on, 1 = skip.
param([string]$Kind = 'tailscale')

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()

$downloadUrl = 'https://tailscale.com/download/windows'

function New-Dialog([string]$message, $icon, [string]$heading = '') {
    $form = New-Object System.Windows.Forms.Form
    $form.Text = 'Micro Modpack'
    $form.FormBorderStyle = 'FixedDialog'
    $form.MaximizeBox = $false
    $form.MinimizeBox = $false
    $form.StartPosition = 'CenterScreen'
    $form.TopMost = $true
    $form.AutoScaleMode = 'Dpi'
    $form.AutoSize = $true
    $form.AutoSizeMode = 'GrowAndShrink'
    $form.Padding = New-Object System.Windows.Forms.Padding(14)
    $form.Icon = $icon

    $layout = New-Object System.Windows.Forms.TableLayoutPanel
    $layout.AutoSize = $true
    $layout.ColumnCount = 2
    $layout.RowCount = 2

    $pic = New-Object System.Windows.Forms.PictureBox
    $pic.Image = $icon.ToBitmap()
    $pic.SizeMode = 'AutoSize'
    $pic.Margin = New-Object System.Windows.Forms.Padding(0, 0, 12, 0)

    $label = New-Object System.Windows.Forms.Label
    $label.AutoSize = $true
    $label.MaximumSize = New-Object System.Drawing.Size(440, 0)
    $label.Font = New-Object System.Drawing.Font('Segoe UI', 10)
    $label.Text = $message

    $textBox = $label
    if ($heading) {
        $title = New-Object System.Windows.Forms.Label
        $title.AutoSize = $true
        $title.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 14)
        $title.Text = $heading
        $title.Margin = New-Object System.Windows.Forms.Padding(0, 0, 0, 6)
        $label.ForeColor = [System.Drawing.SystemColors]::GrayText
        $label.Font = New-Object System.Drawing.Font('Segoe UI', 9)
        $textBox = New-Object System.Windows.Forms.FlowLayoutPanel
        $textBox.FlowDirection = 'TopDown'
        $textBox.AutoSize = $true
        $textBox.WrapContents = $false
        $textBox.Controls.Add($title)
        $textBox.Controls.Add($label)
    }

    $buttons = New-Object System.Windows.Forms.FlowLayoutPanel
    $buttons.AutoSize = $true
    $buttons.FlowDirection = 'LeftToRight'
    $buttons.Anchor = 'Right'
    $buttons.Margin = New-Object System.Windows.Forms.Padding(0, 16, 0, 0)

    $layout.Controls.Add($pic, 0, 0)
    $layout.Controls.Add($textBox, 1, 0)
    $layout.Controls.Add($buttons, 0, 1)
    $layout.SetColumnSpan($buttons, 2)
    $form.Controls.Add($layout)

    return @{ Form = $form; Label = $label; Buttons = $buttons }
}

function New-Button([string]$text) {
    $b = New-Object System.Windows.Forms.Button
    $b.Text = $text
    $b.AutoSize = $true
    $b.Padding = New-Object System.Windows.Forms.Padding(8, 2, 8, 2)
    return $b
}

function Show-Notice([string]$heading, [string]$message, $icon, [int]$autoCloseMs = 0) {
    $d = New-Dialog $message $icon $heading
    if ($autoCloseMs -gt 0) {
        # No buttons: closes by itself, or right away with the X.
        $d.Buttons.Visible = $false
        $timer = New-Object System.Windows.Forms.Timer
        $timer.Interval = $autoCloseMs
        $timer.Add_Tick({ $timer.Stop(); $d.Form.Close() })
        $d.Form.Add_Shown({ $d.Form.Activate(); $timer.Start() })
        [void]$d.Form.ShowDialog()
        $timer.Dispose()
        return
    }
    $ok = New-Button 'OK'
    $ok.Add_Click({ $d.Form.Close() })
    $d.Buttons.Controls.Add($ok)
    $d.Form.AcceptButton = $ok
    $d.Form.Add_Shown({ $d.Form.Activate(); $ok.Focus() })
    [void]$d.Form.ShowDialog()
}

if ($Kind -eq 'cancelled') {
    Show-Notice 'Launch canceled by user' 'An error message is normal.' ([System.Drawing.SystemIcons]::Information) 3000
    exit 0
}
if ($Kind -eq 'syncfailed') {
    Show-Notice 'Launch canceled: the modpack couldn''t update' ("Check your internet and try again. Details are in sync.log in the instance folder.`r`n`r`n" +
        'An error message is normal.') ([System.Drawing.SystemIcons]::Warning)
    exit 0
}

# --- Tailscale's Windows service is stopped ---
if ($Kind -eq 'tailscaleservice') {
    $script:result = 1   # 0 = turn it on, 1 = skip. Closing with X skips.
    $d = New-Dialog ("Tailscale is turned off on this PC.`r`nTailscale is NEEDED to connect to the server.`r`n`r`n" +
        "Click Turn on Tailscale, then click Yes when Windows asks for permission. " +
        "The Windows window will say ""Windows Command Processor"": that's the Micro Modpack turning Tailscale back on.`r`n`r`n" +
        "It also makes Tailscale start with Windows again, so you shouldn't see this again.") `
        ([System.Drawing.SystemIcons]::Warning)
    $on = New-Button 'Turn on Tailscale'
    $skip = New-Button 'Skip (launch without Tailscale)'
    $on.Add_Click({ $script:result = 0; $d.Form.Close() })
    $skip.Add_Click({ $script:result = 1; $d.Form.Close() })
    $d.Buttons.Controls.Add($on)
    $d.Buttons.Controls.Add($skip)
    $d.Form.AcceptButton = $on
    $d.Form.Add_Shown({ $d.Form.Activate(); $on.Focus() })
    [void]$d.Form.ShowDialog()
    exit $script:result
}

# --- Tailscale installed but not signed in ---
if ($Kind -eq 'tailscalelogin') {
    $script:result = 0   # 0 = launch, 1 = cancel. Closing with X launches.
    $d = New-Dialog ("You're NOT signed in to Tailscale.`r`nTailscale is NEEDED to connect to the server.`r`n`r`n" +
        "1. Open Tailscale from the Start menu, or click its icon in the taskbar, bottom right (it may be hidden under the ^ arrow).`r`n" +
        "2. Choose Log in and sign in in your browser.`r`n" +
        "3. Come back here and click Launch game.`r`n`r`n" +
        "The game won't start until you choose.") `
        ([System.Drawing.SystemIcons]::Warning)
    $launch = New-Button 'Launch game'
    $cancel = New-Button 'Cancel launch'
    $launch.Add_Click({ $script:result = 0; $d.Form.Close() })
    $cancel.Add_Click({ $script:result = 1; $d.Form.Close() })
    $d.Buttons.Controls.Add($launch)
    $d.Buttons.Controls.Add($cancel)
    $d.Form.AcceptButton = $launch
    $d.Form.Add_Shown({ $d.Form.Activate(); $launch.Focus() })
    [void]$d.Form.ShowDialog()
    exit $script:result
}

# --- Tailscale missing ---
$script:stage = 1
$script:result = 0   # 0 = launch, 1 = cancel. Closing with X launches.

$d = New-Dialog ("Tailscale is NOT installed.`r`nTailscale is NEEDED to connect to the server.`r`n`r`n" +
    "The game will still start, but you won't be able to join the server until Tailscale is installed and you're signed in.") `
    ([System.Drawing.SystemIcons]::Warning)

$primary = New-Button 'Download Tailscale'
$secondary = New-Button 'I understand, continue anyways'
$primary.TabIndex = 0
$secondary.TabIndex = 1

$primary.Add_Click({
    if ($script:stage -eq 1) {
        Start-Process $downloadUrl
        $script:stage = 2
        $d.Label.Text = "The Tailscale download page is open in your browser.`r`n`r`n" +
            "1. Install Tailscale and sign in.`r`n" +
            "2. Come back here and click Launch game.`r`n`r`n" +
            "The game won't start until you choose."
        $primary.Text = 'Launch game'
        $secondary.Text = 'Cancel launch'
        $primary.Focus()
    } else {
        $script:result = 0
        $d.Form.Close()
    }
})
$secondary.Add_Click({
    $script:result = if ($script:stage -eq 1) { 0 } else { 1 }
    $d.Form.Close()
})

$d.Buttons.Controls.Add($primary)
$d.Buttons.Controls.Add($secondary)
$d.Form.AcceptButton = $primary
$d.Form.Add_Shown({ $d.Form.Activate(); $primary.Focus() })
[void]$d.Form.ShowDialog()
exit $script:result
