# MIUI-Hellas

## Active Directory Messenger (PowerShell)

Το repository περιέχει πλέον ένα script εφαρμογής (`ADMessenger.ps1`) που:

- Κάνει λίστα **όλους** τους χρήστες (Users), τις ομάδες (Groups) και τα Computers από το Active Directory.
- Υποστηρίζει αναζήτηση και φιλτράρισμα ανά τύπο αντικειμένου.
- Υποστηρίζει **multi selection** (Ctrl/Shift) για ταυτόχρονη επιλογή πολλών users/groups/computers.
- Επιτρέπει αποστολή μηνύματος (`msg.exe`) στο επιλεγμένο αντικείμενο:
  - **Χρήστης**: αποστολή στο `SamAccountName`.
  - **Computer**: αποστολή σε όλες τις sessions του υπολογιστή (`/server:<hostname> *`).
  - **Ομάδα**: αποστολή σε όλα τα μέλη (users + computers) της ομάδας.
  - **Πολλαπλή επιλογή**: αποστολή σειριακά σε όλα τα επιλεγμένα αντικείμενα.

## Προαπαιτούμενα

- Windows με PowerShell 5.1+ ή PowerShell 7+
- RSAT Active Directory module (`ActiveDirectory`)
- Δικαιώματα ανάγνωσης στο AD και δικαιώματα για `msg.exe` στους στόχους

## Εκτέλεση

```powershell
powershell -ExecutionPolicy Bypass -File .\ADMessenger.ps1
```

## Σημειώσεις

- Η αποστολή message εξαρτάται από τις πολιτικές ασφαλείας, firewall και αν υπάρχει ενεργή session στον στόχο.
- Αν λείπει το `ActiveDirectory` module, η εφαρμογή θα εμφανίσει μήνυμα σφάλματος κατά την εκκίνηση.
