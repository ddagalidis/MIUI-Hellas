[CmdletBinding()]
param(
    [string]$DomainController = $null,
    [int]$MessageTimeoutSeconds = 60
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

try {
    Import-Module ActiveDirectory -ErrorAction Stop
} catch {
    [System.Windows.Forms.MessageBox]::Show(
        "Αποτυχία φόρτωσης του ActiveDirectory module. Βεβαιώσου ότι είναι εγκατεστημένα τα RSAT tools.`n`n$($_.Exception.Message)",
        'AD Messenger',
        [System.Windows.Forms.MessageBoxButtons]::OK,
        [System.Windows.Forms.MessageBoxIcon]::Error
    ) | Out-Null
    return
}

function Get-ADObjects {
    param([string]$Server)

    $commonParams = @{}
    if ($Server) {
        $commonParams.Server = $Server
    }

    $users = Get-ADUser -Filter * -Properties DisplayName @commonParams |
        Select-Object @{Name='Name';Expression={ if ($_.DisplayName) { $_.DisplayName } else { $_.SamAccountName } }},
                      @{Name='Type';Expression={ 'User' }},
                      @{Name='SamAccountName';Expression={ $_.SamAccountName }},
                      @{Name='DistinguishedName';Expression={ $_.DistinguishedName }}

    $groups = Get-ADGroup -Filter * @commonParams |
        Select-Object @{Name='Name';Expression={ $_.Name }},
                      @{Name='Type';Expression={ 'Group' }},
                      @{Name='SamAccountName';Expression={ $_.SamAccountName }},
                      @{Name='DistinguishedName';Expression={ $_.DistinguishedName }}

    $computers = Get-ADComputer -Filter * -Properties DNSHostName @commonParams |
        Select-Object @{Name='Name';Expression={ if ($_.DNSHostName) { $_.DNSHostName } else { $_.Name } }},
                      @{Name='Type';Expression={ 'Computer' }},
                      @{Name='SamAccountName';Expression={ $_.SamAccountName }},
                      @{Name='DistinguishedName';Expression={ $_.DistinguishedName }}

    return @($users + $groups + $computers | Sort-Object Type, Name)
}

function Send-MessageToTarget {
    param(
        [Parameter(Mandatory)]$Target,
        [Parameter(Mandatory)][string]$Message,
        [string]$Server,
        [int]$Timeout = 60
    )

    $sentCount = 0
    $errors = New-Object System.Collections.Generic.List[string]

    $messageCmd = {
        param($arguments)
        $output = & msg @arguments 2>&1
        return $output
    }

    switch ($Target.Type) {
        'User' {
            try {
                & $messageCmd @($Target.SamAccountName, "/time:$Timeout", $Message) | Out-Null
                $sentCount++
            } catch {
                $errors.Add("User $($Target.Name): $($_.Exception.Message)")
            }
        }
        'Computer' {
            try {
                $computerName = if ($Target.Name -match '\\.') { $Target.Name.Split('.')[0] } else { $Target.Name }
                & $messageCmd @('*', "/server:$computerName", "/time:$Timeout", $Message) | Out-Null
                $sentCount++
            } catch {
                $errors.Add("Computer $($Target.Name): $($_.Exception.Message)")
            }
        }
        'Group' {
            $groupParams = @{ Identity = $Target.DistinguishedName; Recursive = $true }
            if ($Server) { $groupParams.Server = $Server }

            try {
                $members = Get-ADGroupMember @groupParams
            } catch {
                $errors.Add("Group $($Target.Name): αποτυχία ανάκτησης μελών - $($_.Exception.Message)")
                break
            }

            foreach ($member in $members) {
                try {
                    if ($member.objectClass -eq 'user') {
                        $userParams = @{ Identity = $member.DistinguishedName; Properties = 'SamAccountName'; ErrorAction = 'Stop' }
                        if ($Server) { $userParams.Server = $Server }
                        $user = Get-ADUser @userParams
                        & $messageCmd @($user.SamAccountName, "/time:$Timeout", $Message) | Out-Null
                        $sentCount++
                    } elseif ($member.objectClass -eq 'computer') {
                        $computerParams = @{ Identity = $member.DistinguishedName; Properties = 'DNSHostName'; ErrorAction = 'Stop' }
                        if ($Server) { $computerParams.Server = $Server }
                        $computer = Get-ADComputer @computerParams
                        $computerName = if ($computer.DNSHostName) { $computer.DNSHostName.Split('.')[0] } else { $computer.Name }
                        & $messageCmd @('*', "/server:$computerName", "/time:$Timeout", $Message) | Out-Null
                        $sentCount++
                    }
                } catch {
                    $errors.Add("Group member $($member.Name): $($_.Exception.Message)")
                }
            }
        }
    }

    return [PSCustomObject]@{
        SentCount = $sentCount
        Errors = $errors
    }
}

$form = New-Object System.Windows.Forms.Form
$form.Text = 'Active Directory Messenger'
$form.Size = New-Object System.Drawing.Size(960, 680)
$form.StartPosition = 'CenterScreen'
$form.Font = New-Object System.Drawing.Font('Segoe UI', 10)

$title = New-Object System.Windows.Forms.Label
$title.Text = 'Ομάδες / Χρήστες / Computers από το Active Directory'
$title.Location = New-Object System.Drawing.Point(16, 12)
$title.AutoSize = $true
$form.Controls.Add($title)

$searchLabel = New-Object System.Windows.Forms.Label
$searchLabel.Text = 'Αναζήτηση:'
$searchLabel.Location = New-Object System.Drawing.Point(16, 48)
$searchLabel.AutoSize = $true
$form.Controls.Add($searchLabel)

$searchBox = New-Object System.Windows.Forms.TextBox
$searchBox.Location = New-Object System.Drawing.Point(100, 45)
$searchBox.Width = 320
$form.Controls.Add($searchBox)

$refreshButton = New-Object System.Windows.Forms.Button
$refreshButton.Text = 'Ανανέωση'
$refreshButton.Location = New-Object System.Drawing.Point(430, 43)
$refreshButton.Width = 100
$form.Controls.Add($refreshButton)

$listView = New-Object System.Windows.Forms.ListView
$listView.Location = New-Object System.Drawing.Point(16, 80)
$listView.Size = New-Object System.Drawing.Size(910, 390)
$listView.View = [System.Windows.Forms.View]::Details
$listView.FullRowSelect = $true
$listView.GridLines = $true
$listView.MultiSelect = $false
$listView.HideSelection = $false
[void]$listView.Columns.Add('Name', 350)
[void]$listView.Columns.Add('Type', 120)
[void]$listView.Columns.Add('SamAccountName', 180)
[void]$listView.Columns.Add('DistinguishedName', 240)
$form.Controls.Add($listView)

$messageLabel = New-Object System.Windows.Forms.Label
$messageLabel.Text = 'Μήνυμα προς αποστολή:'
$messageLabel.Location = New-Object System.Drawing.Point(16, 486)
$messageLabel.AutoSize = $true
$form.Controls.Add($messageLabel)

$messageBox = New-Object System.Windows.Forms.TextBox
$messageBox.Location = New-Object System.Drawing.Point(16, 512)
$messageBox.Size = New-Object System.Drawing.Size(910, 80)
$messageBox.Multiline = $true
$messageBox.ScrollBars = 'Vertical'
$form.Controls.Add($messageBox)

$sendButton = New-Object System.Windows.Forms.Button
$sendButton.Text = 'Αποστολή Message'
$sendButton.Location = New-Object System.Drawing.Point(16, 602)
$sendButton.Width = 170
$form.Controls.Add($sendButton)

$statusLabel = New-Object System.Windows.Forms.Label
$statusLabel.Text = 'Έτοιμο.'
$statusLabel.Location = New-Object System.Drawing.Point(205, 606)
$statusLabel.AutoSize = $true
$form.Controls.Add($statusLabel)

$allObjects = @()

function Fill-ListView {
    param(
        [array]$Items,
        [string]$Filter
    )

    $listView.Items.Clear()
    $filtered = if ([string]::IsNullOrWhiteSpace($Filter)) {
        $Items
    } else {
        $Items | Where-Object {
            $_.Name -like "*$Filter*" -or $_.SamAccountName -like "*$Filter*" -or $_.Type -like "*$Filter*"
        }
    }

    foreach ($item in $filtered) {
        $row = New-Object System.Windows.Forms.ListViewItem($item.Name)
        [void]$row.SubItems.Add($item.Type)
        [void]$row.SubItems.Add($item.SamAccountName)
        [void]$row.SubItems.Add($item.DistinguishedName)
        $row.Tag = $item
        [void]$listView.Items.Add($row)
    }

    $statusLabel.Text = "Φορτώθηκαν $($filtered.Count) εγγραφές."
}

$loadData = {
    try {
        $statusLabel.Text = 'Φόρτωση αντικειμένων AD...'
        $form.Refresh()
        $script:allObjects = Get-ADObjects -Server $DomainController
        Fill-ListView -Items $script:allObjects -Filter $searchBox.Text
    } catch {
        [System.Windows.Forms.MessageBox]::Show(
            "Σφάλμα φόρτωσης δεδομένων Active Directory:`n$($_.Exception.Message)",
            'AD Messenger',
            [System.Windows.Forms.MessageBoxButtons]::OK,
            [System.Windows.Forms.MessageBoxIcon]::Error
        ) | Out-Null
        $statusLabel.Text = 'Σφάλμα φόρτωσης.'
    }
}

$refreshButton.Add_Click($loadData)

$searchBox.Add_TextChanged({
    Fill-ListView -Items $script:allObjects -Filter $searchBox.Text
})

$sendButton.Add_Click({
    if ($listView.SelectedItems.Count -eq 0) {
        [System.Windows.Forms.MessageBox]::Show('Επίλεξε πρώτα έναν στόχο από τη λίστα.', 'AD Messenger') | Out-Null
        return
    }

    if ([string]::IsNullOrWhiteSpace($messageBox.Text)) {
        [System.Windows.Forms.MessageBox]::Show('Πληκτρολόγησε μήνυμα προς αποστολή.', 'AD Messenger') | Out-Null
        return
    }

    $selected = $listView.SelectedItems[0].Tag
    $statusLabel.Text = "Αποστολή σε $($selected.Name)..."
    $form.Refresh()

    $result = Send-MessageToTarget -Target $selected -Message $messageBox.Text.Trim() -Server $DomainController -Timeout $MessageTimeoutSeconds

    if ($result.Errors.Count -gt 0) {
        $errorText = ($result.Errors -join "`n")
        [System.Windows.Forms.MessageBox]::Show(
            "Ολοκληρώθηκε με σφάλματα.`nΕπιτυχείς αποστολές: $($result.SentCount)`n`n$errorText",
            'AD Messenger',
            [System.Windows.Forms.MessageBoxButtons]::OK,
            [System.Windows.Forms.MessageBoxIcon]::Warning
        ) | Out-Null
        $statusLabel.Text = "Ολοκληρώθηκε με σφάλματα. Επιτυχίες: $($result.SentCount)"
    } else {
        [System.Windows.Forms.MessageBox]::Show(
            "Το μήνυμα στάλθηκε επιτυχώς. Σύνολο αποστολών: $($result.SentCount)",
            'AD Messenger',
            [System.Windows.Forms.MessageBoxButtons]::OK,
            [System.Windows.Forms.MessageBoxIcon]::Information
        ) | Out-Null
        $statusLabel.Text = "Επιτυχής αποστολή. Σύνολο: $($result.SentCount)"
    }
})

& $loadData

[void]$form.ShowDialog()
