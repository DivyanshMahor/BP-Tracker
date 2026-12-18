# BP Tracker

A simple and easy-to-use Blood Pressure Tracker built with Flutter and Dart.

BP Tracker helps users record their blood pressure readings, monitor trends, view statistics, and maintain a history of their measurements.

## Features

- Add new blood pressure readings
- Record systolic (SYS) and diastolic (DIA) values
- Optionally record pulse rate
- Add notes to individual readings
- Edit and delete existing readings
- View the latest BP reading
- Automatic BP category indication
- View average BP and average pulse
- Track the highest systolic reading
- Visual blood pressure graph
- Filter records by 7 days, 30 days, or all time
- Copy BP reports for sharing with a doctor
- Save readings locally on the device

## Tech Stack

- Flutter
- Dart
- Material Design 3
- SharedPreferences
- CustomPainter

## Getting Started

### Prerequisites

- Flutter SDK
- Dart SDK
- Android Studio or VS Code
- Android emulator or physical Android device

### Installation

1. Clone the repository:

   ```bash
   git clone https://github.com/YOUR_USERNAME/bp-tracker.git
   ```

2. Navigate to the project directory:

   ```bash
   cd bp-tracker
   ```

3. Install dependencies:

   ```bash
   flutter pub get
   ```

4. Run the application:

   ```bash
   flutter run
   ```

## Data Storage

The application currently uses SharedPreferences to store BP readings locally on the device.

Cloud synchronization, family sharing, and push notifications are not implemented yet.

## Medical Disclaimer

BP Tracker is intended for personal record-keeping and informational purposes only. It is not a medical device and does not replace professional medical advice, diagnosis, or treatment.

Always consult a qualified healthcare professional regarding blood pressure readings and treatment decisions.

## Future Improvements

- Firebase Authentication
- Cloud Firestore synchronization
- Family member access
- Real-time reading updates
- Push notifications
- Improved reports and analytics

## Author

**Divyansh**

Built with Flutter ❤️
