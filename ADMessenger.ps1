Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

try {
    Import-Module ActiveDirectory -ErrorAction Stop
}
catch {
    [System.Windows.Forms.MessageBox]::Show(
        "Δεν ήταν δυνατή η φόρτωση του module ActiveDirectory. Εγκατέστησε RSAT/AD PowerShell tools.",
        "Σφάλμα",
        [System.Windows.Forms.MessageBoxButtons]::OK,
        [System.Windows.Forms.MessageBoxIcon]::Error
    ) | Out-Null
    throw
}

$form = New-Object System.Windows.Forms.Form
$form.Text = "Active Directory Messenger"
$form.Size = New-Object System.Drawing.Size(1080, 700)
$form.StartPosition = "CenterScreen"

$btnRefresh = New-Object System.Windows.Forms.Button
$btnRefresh.Text = "Ανανέωση"
$btnRefresh.Location = New-Object System.Drawing.Point(20, 20)
$btnRefresh.Size = New-Object System.Drawing.Size(120, 32)

$lblSearch = New-Object System.Windows.Forms.Label
$lblSearch.Text = "Αναζήτηση:"
$lblSearch.Location = New-Object System.Drawing.Point(160, 26)
$lblSearch.AutoSize = $true

$txtSearch = New-Object System.Windows.Forms.TextBox
$txtSearch.Location = New-Object System.Drawing.Point(240, 22)
$txtSearch.Size = New-Object System.Drawing.Size(300, 25)

$comboType = New-Object System.Windows.Forms.ComboBox
$comboType.Location = New-Object System.Drawing.Point(560, 22)
$comboType.Size = New-Object System.Drawing.Size(180, 25)
$comboType.DropDownStyle = "DropDownList"
$comboType.Items.AddRange(@("Όλα", "Χρήστης", "Ομάδα", "Computer"))
$comboType.SelectedIndex = 0

$grid = New-Object System.Windows.Forms.DataGridView
$grid.Location = New-Object System.Drawing.Point(20, 70)
$grid.Size = New-Object System.Drawing.Size(1020, 430)
$grid.SelectionMode = "FullRowSelect"
$grid.MultiSelect = $true
$grid.ReadOnly = $true
$grid.AllowUserToAddRows = $false
$grid.AllowUserToDeleteRows = $false
$grid.AutoSizeColumnsMode = "Fill"

$lblSelected = New-Object System.Windows.Forms.Label
$lblSelected.Text = "Επιλεγμένο αντικείμενο: -"
$lblSelected.Location = New-Object System.Drawing.Point(20, 520)
$lblSelected.Size = New-Object System.Drawing.Size(1020, 25)

$lblMessage = New-Object System.Windows.Forms.Label
$lblMessage.Text = "Μήνυμα:"
$lblMessage.Location = New-Object System.Drawing.Point(20, 550)
$lblMessage.AutoSize = $true

$txtMessage = New-Object System.Windows.Forms.TextBox
$txtMessage.Location = New-Object System.Drawing.Point(90, 546)
$txtMessage.Size = New-Object System.Drawing.Size(820, 25)

$btnSend = New-Object System.Windows.Forms.Button
$btnSend.Text = "Αποστολή"
$btnSend.Location = New-Object System.Drawing.Point(930, 542)
$btnSend.Size = New-Object System.Drawing.Size(110, 32)

$txtLog = New-Object System.Windows.Forms.TextBox
$txtLog.Location = New-Object System.Drawing.Point(20, 585)
$txtLog.Size = New-Object System.Drawing.Size(1020, 70)
$txtLog.Multiline = $true
$txtLog.ReadOnly = $true
$txtLog.ScrollBars = "Vertical"

$form.Controls.AddRange(@(
    $btnRefresh,
    $lblSearch,
    $txtSearch,
    $comboType,
    $grid,
    $lblSelected,
    $lblMessage,
    $txtMessage,
    $btnSend,
    $txtLog
))

$allObjects = @()

function Write-Log {
    param([string]$Message)

    $line = "[{0}] {1}" -f (Get-Date -Format "HH:mm:ss"), $Message
    $txtLog.AppendText($line + [Environment]::NewLine)
}

function Get-ADInventory {
    $users = Get-ADUser -Filter * -Properties DisplayName, SamAccountName, Mail |
        Select-Object @{
            Name       = "Type"
            Expression = { "Χρήστης" }
        }, @{
            Name       = "Name"
            Expression = { if ($_.DisplayName) { $_.DisplayName } else { $_.Name } }
        }, SamAccountName, DistinguishedName, @{
            Name       = "Target"
            Expression = { $_.SamAccountName }
        }

    $groups = Get-ADGroup -Filter * -Properties SamAccountName |
        Select-Object @{
            Name       = "Type"
            Expression = { "Ομάδα" }
        }, Name, SamAccountName, DistinguishedName, @{
            Name       = "Target"
            Expression = { $_.SamAccountName }
        }

    $computers = Get-ADComputer -Filter * -Properties DNSHostName, Name |
        Select-Object @{
            Name       = "Type"
            Expression = { "Computer" }
        }, Name, @{
            Name       = "SamAccountName"
            Expression = { $_.Name }
        }, DistinguishedName, @{
            Name       = "Target"
            Expression = { if ($_.DNSHostName) { $_.DNSHostName } else { $_.Name } }
        }

    return @($users + $groups + $computers)
}

function Apply-Filter {
    $search = $txtSearch.Text.Trim().ToLowerInvariant()
    $typeFilter = $comboType.SelectedItem

    $filtered = $allObjects | Where-Object {
        ($typeFilter -eq "Όλα" -or $_.Type -eq $typeFilter) -and (
            [string]::IsNullOrWhiteSpace($search) -or
            $_.Name.ToLowerInvariant().Contains($search) -or
            $_.SamAccountName.ToLowerInvariant().Contains($search) -or
            $_.DistinguishedName.ToLowerInvariant().Contains($search)
        )
    }

    $grid.DataSource = $null
    $grid.DataSource = [System.Collections.ArrayList]$filtered
    $grid.Columns["DistinguishedName"].HeaderText = "Distinguished Name"
    $grid.Columns["Target"].HeaderText = "Message Target"
}

function Send-MessageToObject {
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Object,
        [Parameter(Mandatory)]
        [string]$Message
    )

    if ([string]::IsNullOrWhiteSpace($Message)) {
        throw "Το μήνυμα δεν μπορεί να είναι κενό."
    }

    switch ($Object.Type) {
        "Χρήστης" {
            & msg.exe $Object.Target $Message
            Write-Log "Μήνυμα στάλθηκε στον χρήστη '$($Object.Name)'."
        }
        "Computer" {
            & msg.exe * /server:$($Object.Target) /time:60 $Message
            Write-Log "Μήνυμα στάλθηκε στο computer '$($Object.Name)' ($($Object.Target))."
        }
        "Ομάδα" {
            $members = Get-ADGroupMember -Identity $Object.SamAccountName -Recursive
            if (-not $members) {
                Write-Log "Η ομάδα '$($Object.Name)' δεν έχει μέλη."
                return
            }

            foreach ($member in $members) {
                if ($member.objectClass -eq "user") {
                    try {
                        $u = Get-ADUser -Identity $member.SamAccountName
                        & msg.exe $u.SamAccountName $Message
                        Write-Log "Στάλθηκε σε μέλος χρήστη: $($u.SamAccountName)"
                    }
                    catch {
                        Write-Log "Αποτυχία αποστολής σε χρήστη '$($member.SamAccountName)': $($_.Exception.Message)"
                    }
                }
                elseif ($member.objectClass -eq "computer") {
                    try {
                        $c = Get-ADComputer -Identity $member.SamAccountName -Properties DNSHostName
                        $target = if ($c.DNSHostName) { $c.DNSHostName } else { $c.Name }
                        & msg.exe * /server:$target /time:60 $Message
                        Write-Log "Στάλθηκε σε μέλος computer: $target"
                    }
                    catch {
                        Write-Log "Αποτυχία αποστολής σε computer '$($member.SamAccountName)': $($_.Exception.Message)"
                    }
                }
            }

            Write-Log "Ολοκληρώθηκε αποστολή στην ομάδα '$($Object.Name)'."
        }
        default {
            throw "Μη υποστηριζόμενος τύπος αντικειμένου: $($Object.Type)"
        }
    }
}

function Get-SelectedObjects {
    $selectedRows = @($grid.SelectedRows)
    if ($selectedRows.Count -eq 0) {
        return @()
    }

    $selectedObjects = foreach ($row in $selectedRows) {
        if ($null -ne $row.DataBoundItem) {
            $row.DataBoundItem
        }
    }

    return @($selectedObjects)
}

$btnRefresh.Add_Click({
    try {
        Write-Log "Φόρτωση αντικειμένων από Active Directory..."
        $allObjects = Get-ADInventory
        Apply-Filter
        Write-Log "Φορτώθηκαν συνολικά $($allObjects.Count) αντικείμενα."
    }
    catch {
        Write-Log "Σφάλμα φόρτωσης: $($_.Exception.Message)"
    }
})

$txtSearch.Add_TextChanged({ Apply-Filter })
$comboType.Add_SelectedIndexChanged({ Apply-Filter })

$grid.Add_SelectionChanged({
    $selectedObjects = Get-SelectedObjects

    if ($selectedObjects.Count -eq 0) {
        $lblSelected.Text = "Επιλεγμένο αντικείμενο: -"
    }
    elseif ($selectedObjects.Count -eq 1) {
        $selected = $selectedObjects[0]
        $lblSelected.Text = "Επιλεγμένο αντικείμενο: [$($selected.Type)] $($selected.Name) - $($selected.Target)"
    }
    else {
        $previewNames = ($selectedObjects | Select-Object -First 3 -ExpandProperty Name) -join ", "
        if ($selectedObjects.Count -gt 3) {
            $previewNames += ", ..."
        }

        $lblSelected.Text = "Επιλεγμένα αντικείμενα: $($selectedObjects.Count) ($previewNames)"
    }
})

$btnSend.Add_Click({
    $selectedObjects = Get-SelectedObjects

    if ($selectedObjects.Count -eq 0) {
        Write-Log "Επίλεξε πρώτα ένα αντικείμενο από τη λίστα."
        return
    }

    try {
        Write-Log "Έναρξη αποστολής σε $($selectedObjects.Count) επιλεγμένα αντικείμενα."

        foreach ($selected in $selectedObjects) {
            try {
                Send-MessageToObject -Object $selected -Message $txtMessage.Text.Trim()
            }
            catch {
                Write-Log "Σφάλμα σε '$($selected.Name)': $($_.Exception.Message)"
            }
        }

        Write-Log "Ολοκληρώθηκε η αποστολή για τα επιλεγμένα αντικείμενα."
    }
    catch {
        Write-Log "Σφάλμα αποστολής: $($_.Exception.Message)"
    }
})

try {
    Write-Log "Εκκίνηση εφαρμογής..."
    $allObjects = Get-ADInventory
    Apply-Filter
    Write-Log "Έτοιμο."
}
catch {
    Write-Log "Αποτυχία αρχικοποίησης: $($_.Exception.Message)"
}

[void]$form.ShowDialog()
