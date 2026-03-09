# MIUI-Hellas - AD Messenger

Μικρή εφαρμογή σε PowerShell (Windows Forms) για περιβάλλον Active Directory που:

- Φορτώνει και εμφανίζει **Users**, **Groups**, **Computers** από το AD.
- Σου επιτρέπει να επιλέξεις ένα αντικείμενο από τη λίστα.
- Στέλνει μήνυμα με `msg.exe` στον επιλεγμένο στόχο:
  - **User**: αποστολή στο `SamAccountName`
  - **Computer**: αποστολή στο `DNSHostName` (ή Name αν λείπει)
  - **Group**: κάνει resolve τα μέλη recursively και στέλνει σε users/computers

## Απαιτήσεις

- Windows με PowerShell 5.1+
- RSAT / ActiveDirectory module (`Get-ADUser`, `Get-ADGroup`, `Get-ADComputer`)
- Δικαιώματα ανάγνωσης AD και δικαιώματα για `msg.exe`

## Εκτέλεση

```powershell
powershell -ExecutionPolicy Bypass -File .\ADMessengerApp.ps1
```

## Σημειώσεις

- Αν κάποιο endpoint δεν δέχεται `msg.exe`, θα εμφανιστεί αποτυχία για τον συγκεκριμένο παραλήπτη.
- Σε Groups, αγνοούνται μέλη που δεν είναι `user` ή `computer`.
