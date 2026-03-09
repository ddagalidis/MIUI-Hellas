# MIUI-Hellas

## AD Messenger (PowerShell)

Προστέθηκε το `ADMessenger.ps1`, ένα μικρό GUI εργαλείο για Windows που:

- κάνει λίστα **όλους τους Users, Groups και Computers** από το Active Directory,
- επιτρέπει φιλτράρισμα/αναζήτηση,
- στέλνει message με `msg.exe` στο επιλεγμένο αντικείμενο,
- αν επιλεγεί Group, κάνει προσπάθεια αποστολής σε όλα τα μέλη (users/computers).

## Προαπαιτούμενα

- Windows με PowerShell 5.1+ (ή PowerShell 7 με Windows Forms διαθέσιμο).
- Εγκατεστημένο module `ActiveDirectory` (RSAT).
- Δικαιώματα για ανάγνωση AD και για αποστολή `msg` στα endpoints.

## Εκτέλεση

```powershell
powershell -ExecutionPolicy Bypass -File .\ADMessenger.ps1
```

Προαιρετικά μπορείς να ορίσεις συγκεκριμένο Domain Controller και timeout:

```powershell
powershell -ExecutionPolicy Bypass -File .\ADMessenger.ps1 -DomainController dc01.contoso.local -MessageTimeoutSeconds 90
```
