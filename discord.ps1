# --- Hide PowerShell Console Window ---
$hideConsole = '[DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);'
$type = Add-Type -MemberDefinition $hideConsole -Name "Win32ShowWindow" -Namespace "Win32" -PassThru
$process = Get-Process -Id $PID
$type::ShowWindow($process.MainWindowHandle, 0)

# --- Load GUI Assemblies ---
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

$webhookUrl = "https://discord.com/api/webhooks/1521586330193104978/bMxXW9gzWVfV95nZR7CdZc42y53q0vE1tUa3YYbakL5WKbnetzM9wehxABhmgYuCWQOp"

# --- Modern Color Palette ---
$bgDark      = [System.Drawing.Color]::FromArgb(49, 51, 56)
$bgInput     = [System.Drawing.Color]::FromArgb(56, 58, 64)
$bgDropZone  = [System.Drawing.Color]::FromArgb(43, 45, 49)
$textWhite   = [System.Drawing.Color]::FromArgb(242, 243, 245)
$textMuted   = [System.Drawing.Color]::FromArgb(148, 155, 164)
$discordBlue = [System.Drawing.Color]::FromArgb(88, 101, 242)
$successGreen= [System.Drawing.Color]::FromArgb(35, 165, 90)
$errorRed    = [System.Drawing.Color]::FromArgb(242, 63, 67)

# --- Form Configuration ---
$form = New-Object System.Windows.Forms.Form
$form.Text = "Discord Share Terminal"
$form.Size = New-Object System.Drawing.Size(460, 520)
$form.StartPosition = "CenterScreen"
$form.FormBorderStyle = "FixedDialog"
$form.BackColor = $bgDark
$form.MaximizeBox = $false

$fontLabel = New-Object System.Drawing.Font("Segoe UI", 10, [System.Drawing.FontStyle]::Bold)
$fontInput = New-Object System.Drawing.Font("Segoe UI", 10, [System.Drawing.FontStyle]::Regular)
$fontDrop  = New-Object System.Drawing.Font("Segoe UI", 11, [System.Drawing.FontStyle]::Bold)

# --- Text Message Label & Box ---
$lblText = New-Object System.Windows.Forms.Label
$lblText.Text = "MESSAGE"
$lblText.ForeColor = $textMuted
$lblText.Font = $fontLabel
$lblText.Location = New-Object System.Drawing.Point(25, 20)
$lblText.Size = New-Object System.Drawing.Size(200, 20)
$form.Controls.Add($lblText)

$txtMessage = New-Object System.Windows.Forms.TextBox
$txtMessage.Location = New-Object System.Drawing.Point(25, 45)
$txtMessage.Size = New-Object System.Drawing.Size(395, 75)
$txtMessage.Multiline = $true
$txtMessage.BackColor = $bgInput
$txtMessage.ForeColor = $textWhite
$txtMessage.BorderStyle = "None"
$txtMessage.Font = $fontInput
$form.Controls.Add($txtMessage)

# --- Drag and Drop Area ---
$lblDrop = New-Object System.Windows.Forms.Label
$lblDrop.Text = "Drop Multiple Files Here"
$lblDrop.Location = New-Object System.Drawing.Point(25, 145)
$lblDrop.Size = New-Object System.Drawing.Size(395, 80)
$lblDrop.BorderStyle = "None"
$lblDrop.BackColor = $bgDropZone
$lblDrop.ForeColor = $textMuted
$lblDrop.TextAlign = "MiddleCenter"
$lblDrop.Font = $fontDrop
$form.AllowDrop = $true
$lblDrop.AllowDrop = $true
$form.Controls.Add($lblDrop)

# --- File List Display (New feature for tracking multiple files) ---
$lstFiles = New-Object System.Windows.Forms.ListBox
$lstFiles.Location = New-Object System.Drawing.Point(25, 240)
$lstFiles.Size = New-Object System.Drawing.Size(395, 80)
$lstFiles.BackColor = $bgDropZone
$lstFiles.ForeColor = $textWhite
$lstFiles.BorderStyle = "None"
$lstFiles.Font = $fontInput
$form.Controls.Add($lstFiles)

$script:droppedFiles = @()

# Drag and Drop Events
$lblDrop.Add_DragEnter({
    param($sender, $e)
    if ($e.Data.GetDataPresent([System.Windows.Forms.DataFormats]::FileDrop)) {
        $e.Effect = [System.Windows.Forms.DragDropEffects]::Copy
    } else {
        $e.Effect = [System.Windows.Forms.DragDropEffects]::None
    }
})

$lblDrop.Add_DragDrop({
    param($sender, $e)
    # Append new dropped files to any files already sitting there
    $newFiles = $e.Data.GetData([System.Windows.Forms.DataFormats]::FileDrop)
    $script:droppedFiles += $newFiles
    
    # Update visual list box
    $lstFiles.Items.Clear()
    foreach ($file in $script:droppedFiles) {
        $name = Split-Path $file -Leaf
        $lstFiles.Items.Add($name) | Out-Null
    }

    if ($script:droppedFiles.Count -gt 0) {
        $lblDrop.BackColor = $successGreen
        $lblDrop.ForeColor = $textWhite
        $count = $script:droppedFiles.Count
        $lblDrop.Text = "Files loaded: " + $count
    }
})

# --- Send Button ---
$btnSend = New-Object System.Windows.Forms.Button
$btnSend.Text = "Send to Discord"
$btnSend.Location = New-Object System.Drawing.Point(25, 345)
$btnSend.Size = New-Object System.Drawing.Size(395, 45)
$btnSend.BackColor = $discordBlue
$btnSend.ForeColor = $textWhite
$btnSend.FlatStyle = "Flat"
$btnSend.FlatAppearance.BorderSize = 0
$btnSend.Font = $fontLabel
$form.Controls.Add($btnSend)

# Status Label
$lblStatus = New-Object System.Windows.Forms.Label
$lblStatus.Location = New-Object System.Drawing.Point(25, 415)
$lblStatus.Size = New-Object System.Drawing.Size(395, 25)
$lblStatus.TextAlign = "MiddleCenter"
$lblStatus.ForeColor = $textMuted
$lblStatus.Font = $fontInput
$form.Controls.Add($lblStatus)

# --- Send Logic ---
$btnSend.Add_Click({
    $messageText = $txtMessage.Text.Trim()
    
    if ($messageText -eq "" -and $script:droppedFiles.Count -eq 0) {
        $lblStatus.ForeColor = $errorRed
        $lblStatus.Text = "Please write a message or add a file first."
        return
    }

    $lblStatus.ForeColor = $textWhite
    $lblStatus.Text = "Sending payload..."
    $btnSend.Enabled = $false

    try {
        $Boundary = [System.Guid]::NewGuid().ToString()
        $MultipartForm = [System.Collections.Generic.List[Byte]]::new()
        $LF = "`r`n"

        if ($messageText -ne "") {
            $TextField = "--" + $Boundary + $LF + 'Content-Disposition: form-data; name="content"' + $LF + $LF + $messageText + $LF
            $MultipartForm.AddRange([System.Text.Encoding]::UTF8.GetBytes($TextField))
        }

        $fileIndex = 0
        foreach ($filePath in $script:droppedFiles) {
            if (Test-Path $filePath) {
                $fileName = Split-Path $filePath -Leaf
                $fileBytes = [System.IO.File]::ReadAllBytes($filePath)
                
                $FileHeader = "--" + $Boundary + $LF + 'Content-Disposition: form-data; name="file' + $fileIndex + '"; filename="' + $fileName + '"' + $LF + 'Content-Type: application/octet-stream' + $LF + $LF
                
                $MultipartForm.AddRange([System.Text.Encoding]::UTF8.GetBytes($FileHeader))
                $MultipartForm.AddRange($fileBytes)
                $MultipartForm.AddRange([System.Text.Encoding]::UTF8.GetBytes($LF))
                $fileIndex++
            }
        }

        $Closing = "--" + $Boundary + "--" + $LF
        $MultipartForm.AddRange([System.Text.Encoding]::UTF8.GetBytes($Closing))

        $Params = @{
            Uri         = $webhookUrl
            Method      = 'Post'
            ContentType = "multipart/form-data; boundary=$Boundary"
            Body        = $MultipartForm.ToArray()
        }
        
        $Result = Invoke-RestMethod @Params

        $lblStatus.ForeColor = $successGreen
        $lblStatus.Text = "Sent successfully!"
        $txtMessage.Text = ""
        $script:droppedFiles = @()
        $lstFiles.Items.Clear()
        $lblDrop.BackColor = $bgDropZone
        $lblDrop.ForeColor = $textMuted
        $lblDrop.Text = "Drop Multiple Files Here"
        
    } catch {
        $lblStatus.ForeColor = $errorRed
        $lblStatus.Text = "Failed to transmit message."
    } finally {
        $btnSend.Enabled = $true
    }
})

$form.ShowDialog() | Out-Null