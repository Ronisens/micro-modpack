# Micro Modpack - shown by sync.bat when Tailscale isn't installed.
# Never blocks the game: every button (and the X) lets the launch continue.
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()

$downloadUrl = 'https://tailscale.com/download/windows'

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
$form.Icon = [System.Drawing.SystemIcons]::Warning

$layout = New-Object System.Windows.Forms.TableLayoutPanel
$layout.AutoSize = $true
$layout.ColumnCount = 2
$layout.RowCount = 2

$icon = New-Object System.Windows.Forms.PictureBox
$icon.Image = [System.Drawing.SystemIcons]::Warning.ToBitmap()
$icon.SizeMode = 'AutoSize'
$icon.Margin = New-Object System.Windows.Forms.Padding(0, 0, 12, 0)

$text = New-Object System.Windows.Forms.Label
$text.AutoSize = $true
$text.MaximumSize = New-Object System.Drawing.Size(420, 0)
$text.Font = New-Object System.Drawing.Font('Segoe UI', 10)
$text.Text = "Tailscale is NOT installed.`r`nTailscale is NEEDED to connect to the server.`r`n`r`nThe game will still start, but you won't be able to join the server until Tailscale is installed and you're signed in."

$buttons = New-Object System.Windows.Forms.FlowLayoutPanel
$buttons.AutoSize = $true
$buttons.FlowDirection = 'RightToLeft'
$buttons.Dock = 'Fill'
$buttons.Margin = New-Object System.Windows.Forms.Padding(0, 16, 0, 0)

$continue = New-Object System.Windows.Forms.Button
$continue.Text = 'I understand, continue anyways'
$continue.AutoSize = $true
$continue.Padding = New-Object System.Windows.Forms.Padding(8, 2, 8, 2)
$continue.Add_Click({ $form.Close() })

$download = New-Object System.Windows.Forms.Button
$download.Text = 'Download Tailscale'
$download.AutoSize = $true
$download.Padding = New-Object System.Windows.Forms.Padding(8, 2, 8, 2)
$download.Add_Click({
    Start-Process $downloadUrl
    $form.Close()
})

$buttons.Controls.Add($continue)
$buttons.Controls.Add($download)

$layout.Controls.Add($icon, 0, 0)
$layout.Controls.Add($text, 1, 0)
$layout.Controls.Add($buttons, 0, 1)
$layout.SetColumnSpan($buttons, 2)
$form.Controls.Add($layout)

$form.AcceptButton = $download
$form.CancelButton = $continue
$form.Add_Shown({ $form.Activate() })
[void]$form.ShowDialog()
exit 0
