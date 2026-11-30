// Heavy work (decoding, rendering, STL) runs on background isolates.
import 'dart:async';
import 'dart:isolate';

/// Tests run work inline so it finishes under the fake test clock.
bool runInBackground = true;

Future<T> background<T>(FutureOr<T> Function() work) =>
    runInBackground ? Isolate.run(work) : Future.sync(work);
