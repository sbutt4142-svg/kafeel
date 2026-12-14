# KAFEEL

Point of sale app for small and medium grocery shops. Urdu and English, works offline,
runs on Android and in a phone browser (Flutter).

## What it does (version one)

- Sale by camera barcode scan, loose items by weight, Cash or Credit (khata) at checkout
- Delivery entry per distributor with free quantity, price-change prompt, purchase bill to match the company bill
- FIFO stock cost, so profit is real profit
- Khata for credit customers and for distributors (payments matched to bills)
- Today / week / month report, daily cash closing, expenses, returns, low stock order list

## Code layout

- `lib/core/` business rules in plain Dart (`shop.dart`), fully unit tested
- `lib/data/` on-device storage (sembast: file on Android, IndexedDB on web)
- `lib/app/` app state and Urdu/English text
- `lib/ui/` screens

## Run

```
flutter pub get
flutter test
flutter run -d chrome     # or an Android device
```
