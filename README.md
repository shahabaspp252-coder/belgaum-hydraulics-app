# BELGAUM HYDRAULICS — Flutter source project

## Requirements
- Flutter stable SDK
- Android Studio + Android SDK for Android builds
- Visual Studio 2022 with Desktop development with C++ for Windows builds
- VS Code (optional)

## Run
```bash
flutter doctor
flutter pub get
flutter run
```

For Windows:
```bash
flutter config --enable-windows-desktop
flutter run -d windows
```

Build Android APK:
```bash
flutter build apk --release
```
APK: `build/app/outputs/flutter-apk/app-release.apk`

Build Windows:
```bash
flutter build windows --release
```

## Included in this starter
- Yellow and white interface
- English, Malayalam and Hindi selector for navigation and selected labels
- Local SQLite database
- Customer add/search/delete
- Tool and spare-part records with quantity, purchase rate and selling rate
- Income and expense records
- Job cards with bill, paid and pending amounts
- Dashboard totals
- PDF payment receipt preview and platform print/share
- Local database backup to Downloads

## Important before real business use
This is a functional starter source project, not a fully production-secured multi-user/cloud system.
- Owner/Staff/Customer menu currently changes a role label only. Secure login and role permissions are not implemented.
- Online/cloud backup is not connected; current backup is a local file copy. Firebase or Supabase setup and credentials are needed for cloud sync.
- Customer portal, invoice PDF, GST/tax fields, supplier ledger, stock movement history, edit/restore screens, and automated backup still need implementation.
- Malayalam/Hindi PDF font embedding is not configured; PDF receipt labels are currently English.
- Make regular backups and test restore before relying on this for business accounting.
- Not an official JCB product and not affiliated with JCB.
