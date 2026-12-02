# JIBON Issues 3 & 4 — Implementation notes

## Routine / alarm
- Custom audio picker copies mp3/m4a/wav/ogg to the app's documents folder.
- Per-routine tone, ducked tone and recorded voice volume stored in existing routines table via additive columns.
- Android native foreground alarm uses two MediaPlayer instances; tone continues at reduced volume during voice and restores afterwards.
- Flutter in-app alarm preview uses the same ducking model.
- Actual output is still limited by phone alarm/media volume and audio focus.

## Wallet and loans
- Opening balance stored separately in wallet_settings.
- Loan taken: wallet increases; loan given: wallet decreases.
- Loan repayment: wallet decreases; loan collection: wallet increases.
- All loan movements use transactions.source starting with loan_, excluded from income/expense reports.
- Atomic SQLite transactions avoid partial loan/ledger updates.
- No automatic back-posting of legacy loans/payments, to prevent double counting.
- Existing transaction history still contributes to wallet balance.

## Testing needed on device
- flutter pub get (new file_picker dependency)
- flutter analyze, flutter build apk
- Custom ringtone pick, alarm firing in background, ducking and dismiss.
- Loan balance validation and payment reversal; verify legacy records.
- Back up SQLite data before installing/test migration.
