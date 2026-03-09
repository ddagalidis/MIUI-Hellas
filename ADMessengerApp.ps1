#requires -Version 5.1
#requires -Modules ActiveDirectory

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

function Show-ErrorMessage {
    param([string]$Message)
    [System.Windows.Forms.MessageBox]::Show($Message, 'Σφάλμα', 'OK', 'Error') | Out-Null
}

function Show-InfoMessage {
    param([string]$Message)
    [System.Windows.Forms.MessageBox]::Show($Message, 'Ενημέρωση', 'OK', 'Information') | Out-Null
}

function Resolve-TargetList {
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$SelectedRow
    )

    $targets = New-Object System.Collections.Generic.List[string]

    switch ($SelectedRow.Type) {
        'Computer' {
            if ($SelectedRow.Host) {
                $targets.Add($SelectedRow.Host)
            }
        }
        'User' {
            if ($SelectedRow.SamAccountName) {
                $targets.Add($SelectedRow.SamAccountName)
            }
        }
        'Group' {
            if ($SelectedRow.DistinguishedName) {
                $members = Get-ADGroupMember -Identity $SelectedRow.DistinguishedName -Recursive -ErrorAction Stop

                foreach ($member in $members) {
                    if ($member.objectClass -eq 'computer') {
                        $computer = Get-ADComputer -Identity $member.DistinguishedName -Properties DNSHostName -ErrorAction SilentlyContinue
                        if ($computer -and $computer.DNSHostName) {
                            $targets.Add($computer.DNSHostName)
                        }
                        continue
                    }

                    if ($member.objectClass -eq 'user') {
                        $targets.Add($member.SamAccountName)
                    }
                }
            }
        }
    }

    return $targets | Select-Object -Unique
}

function Send-MessageToTarget {
    param(
        [Parameter(Mandatory)]
        [string]$Target,
        [Parameter(Mandatory)]
        [string]$MessageText
    )

    $arguments = @($Target, '/TIME:120', $MessageText)
    $output = & msg.exe @arguments 2>&1
    return [pscustomobject]@{
        Target = $Target
        Success = ($LASTEXITCODE -eq 0)
        Output = ($output -join [Environment]::NewLine)
    }
}

function Load-AdObjects {
    param(
        [Parameter(Mandatory)]
        [System.Windows.Forms.DataGridView]$Grid,
        [Parameter(Mandatory)]
        [System.Windows.Forms.TextBox]$StatusBox
    )

    try {
        $rows = New-Object System.Collections.Generic.List[object]

        $users = Get-ADUser -Filter * -Properties DisplayName, SamAccountName
        foreach ($user in $users) {
            $rows.Add([pscustomobject]@{
                Type = 'User'
                Name = if ($user.DisplayName) { $user.DisplayName } else { $user.Name }
                SamAccountName = $user.SamAccountName
                Host = ''
                DistinguishedName = $user.DistinguishedName
            })
        }

        $groups = Get-ADGroup -Filter *
        foreach ($group in $groups) {
            $rows.Add([pscustomobject]@{
                Type = 'Group'
                Name = $group.Name
                SamAccountName = ''
                Host = ''
                DistinguishedName = $group.DistinguishedName
            })
        }

        $computers = Get-ADComputer -Filter * -Properties DNSHostName
        foreach ($computer in $computers) {
            $rows.Add([pscustomobject]@{
                Type = 'Computer'
                Name = $computer.Name
                SamAccountName = ''
                Host = if ($computer.DNSHostName) { $computer.DNSHostName } else { $computer.Name }
                DistinguishedName = $computer.DistinguishedName
            })
        }

        $Grid.DataSource = $rows
        $StatusBox.Text = "Βρέθηκαν $($rows.Count) αντικείμενα στο Active Directory."
    }
    catch {
        Show-ErrorMessage "Αποτυχία ανάκτησης αντικειμένων από AD: $($_.Exception.Message)"
        $StatusBox.Text = 'Αποτυχία φόρτωσης δεδομένων.'
    }
}

$form = New-Object System.Windows.Forms.Form
$form.Text = 'AD Messenger'
$form.Size = New-Object System.Drawing.Size(1100, 700)
$form.StartPosition = 'CenterScreen'

$grid = New-Object System.Windows.Forms.DataGridView
$grid.Location = New-Object System.Drawing.Point(12, 12)
$grid.Size = New-Object System.Drawing.Size(1060, 440)
$grid.ReadOnly = $true
$grid.AutoSizeColumnsMode = 'Fill'
$grid.SelectionMode = 'FullRowSelect'
$grid.MultiSelect = $false
$grid.AllowUserToAddRows = $false
$grid.AllowUserToDeleteRows = $false

$messageLabel = New-Object System.Windows.Forms.Label
$messageLabel.Location = New-Object System.Drawing.Point(12, 470)
$messageLabel.Size = New-Object System.Drawing.Size(200, 20)
$messageLabel.Text = 'Μήνυμα προς αποστολή:'

$messageTextBox = New-Object System.Windows.Forms.TextBox
$messageTextBox.Location = New-Object System.Drawing.Point(12, 495)
$messageTextBox.Size = New-Object System.Drawing.Size(1060, 90)
$messageTextBox.Multiline = $true

$loadButton = New-Object System.Windows.Forms.Button
$loadButton.Location = New-Object System.Drawing.Point(12, 600)
$loadButton.Size = New-Object System.Drawing.Size(180, 35)
$loadButton.Text = 'Ανανέωση λίστας'

$sendButton = New-Object System.Windows.Forms.Button
$sendButton.Location = New-Object System.Drawing.Point(205, 600)
$sendButton.Size = New-Object System.Drawing.Size(240, 35)
$sendButton.Text = 'Αποστολή στο επιλεγμένο αντικείμενο'

$statusBox = New-Object System.Windows.Forms.TextBox
$statusBox.Location = New-Object System.Drawing.Point(460, 600)
$statusBox.Size = New-Object System.Drawing.Size(612, 35)
$statusBox.ReadOnly = $true

$loadButton.Add_Click({
    Load-AdObjects -Grid $grid -StatusBox $statusBox
})

$sendButton.Add_Click({
    if ($grid.SelectedRows.Count -eq 0) {
        Show-ErrorMessage 'Επίλεξε πρώτα μία εγγραφή από τη λίστα.'
        return
    }

    if ([string]::IsNullOrWhiteSpace($messageTextBox.Text)) {
        Show-ErrorMessage 'Γράψε μήνυμα πριν την αποστολή.'
        return
    }

    $selected = $grid.SelectedRows[0].DataBoundItem

    try {
        $targetList = Resolve-TargetList -SelectedRow $selected
    }
    catch {
        Show-ErrorMessage "Δεν ήταν δυνατή η επίλυση παραληπτών: $($_.Exception.Message)"
        return
    }

    if (-not $targetList -or $targetList.Count -eq 0) {
        Show-ErrorMessage 'Δεν βρέθηκαν παραλήπτες για το επιλεγμένο αντικείμενο.'
        return
    }

    $results = foreach ($target in $targetList) {
        Send-MessageToTarget -Target $target -MessageText $messageTextBox.Text
    }

    $failed = $results | Where-Object { -not $_.Success }
    if ($failed.Count -gt 0) {
        $details = ($failed | ForEach-Object { "$($_.Target): $($_.Output)" }) -join [Environment]::NewLine
        Show-ErrorMessage "Το μήνυμα στάλθηκε μερικώς. Αποτυχίες:$([Environment]::NewLine)$details"
        $statusBox.Text = "Ολοκλήρωση με σφάλματα ($($failed.Count)/$($results.Count))."
        return
    }

    Show-InfoMessage "Η αποστολή ολοκληρώθηκε επιτυχώς σε $($results.Count) παραλήπτες."
    $statusBox.Text = "Επιτυχής αποστολή σε $($results.Count) παραλήπτες."
})

$form.Controls.Add($grid)
$form.Controls.Add($messageLabel)
$form.Controls.Add($messageTextBox)
$form.Controls.Add($loadButton)
$form.Controls.Add($sendButton)
$form.Controls.Add($statusBox)

Load-AdObjects -Grid $grid -StatusBox $statusBox
[void]$form.ShowDialog()
