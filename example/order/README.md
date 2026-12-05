# Book order example

Prepare an order for six copies of three book titles and watch the home screen widget track the total. The app includes the order and a sample update, so the demo works offline as soon as you install the APK.

## Try the demo

1. Open the order app. A fresh installation starts with two of six copies ready. On later launches, the app restores your saved order.
2. Add the order widget from your phone’s home screen widget picker.
3. In the app, tap the sample update button labeled **4/6**. Two titles now have two copies ready each. Return to the home screen and check the new total on the same widget.
4. Use **+** and **−** to adjust the number ready for each title. Close and reopen the app to check that it retains your progress.

The sample update uses the same validation, storage, and controller calls as a response from an API.

## Run from source

With Flutter and the platform build tools installed, run the following from the repository root. Select your device if Flutter prompts you.

```bash
order_host="$(mktemp -d)/fnw_order_host"
tool/reproduce_host.sh --example=order "$order_host"
cd "$order_host"
flutter run
```

The script generates the WidgetKit and Glance sources, integrates them into the example host, and runs analysis and tests. To build a release APK, run `flutter build apk --release` in the host directory.

## Use data from your app

When an order changes, pass the total to the generated controller. It persists the integer in native storage and requests a widget refresh. The operating system schedules the display update.

```dart
import 'generated/order_controller.dart';

Future<void> updateOrder(Iterable<int> preparedCopies) async {
  final total = preparedCopies.fold<int>(0, (sum, copies) => sum + copies);
  await const OrderWidgetController().update(total);
}
```

The [widget definition](lib/order_widget_definition.dart) accepts values from 0 to 6 and displays `{value}/6`. The controller rejects out-of-range updates. Use `read` to retrieve the last stored total.

### Connect an existing API (optional)

Set `ORDER_SERVER_URL` to your HTTPS base URL before running these commands from the repository root.

```bash
order_host="$(mktemp -d)/fnw_order_host"
ORDER_SERVER_URL="$ORDER_SERVER_URL" tool/reproduce_host.sh --example=order "$order_host"
cd "$order_host"
flutter run --dart-define="ORDER_SERVER_URL=$ORDER_SERVER_URL"
```

In this mode, the app requests `GET /order` on startup, when it returns to the foreground, and when you tap refresh. This example response has four prepared copies.

```json
{
  "version": 3,
  "lines": [
    {"id": "l1", "title": "The Name of the Rose", "quantity": 2, "prepared": 2},
    {"id": "l2", "title": "One Hundred Years of Solitude", "quantity": 1, "prepared": 0},
    {"id": "l3", "title": "The Shadow of the Wind", "quantity": 3, "prepared": 2}
  ]
}
```

The app applies newer versions. When a line includes `prepared`, that count replaces its local progress. When the field is omitted, the app keeps the local count up to the new quantity. A connection failure or invalid response leaves the last valid order available. The cache holds the order details, while native storage retains each title’s progress and the total. See the [synchronization logic](lib/order_preparation.dart).
