# Live text and control recovery

The live session accepts single-line UTF-8 text up to 4,096 bytes. Up to 32 printable ASCII characters use the existing keyboard path. Other supported text replaces the general clipboard, then sends Command-V as separate Indigo key events. The client waits for the final key release. Delivery does not prove that the selected field accepted the paste. Check the next image before continuing. No previous clipboard contents are read or restored. The supervised probe retains its original text restrictions.

The screenshot session checks the foreground process locally. A successful read is followed by a 250 ms delay. A slow read or command can extend this interval. The monitor requests only the foreground process and sends no process ID to the model. It cannot detect a view change within an app. Before the first successful lookup, or when the service is missing, existing screenshot safeguards remain in effect. After binding, three failed reads pause input until a successful lookup. Each failed lookup drops the reader so the next attempt reconnects.

A detected app switch or retryable input failure closes input admission, discards queued commands and pending launches, releases held inputs, and drains the in-flight screenshot. A fresh frame must arrive before control resumes. A failed command is never replayed. Input repair can reopen the touch, keyboard and button services up to three consecutive times on the existing tunnel. A lost tunnel or revoked pairing still requires reconnection.

## Verification

Run `bash Scripts/test-live.sh`, `bash Scripts/test-launch-worker.sh` and, after the native build, `cargo test --manifest-path .build/glide-pairing/Rust/Cargo.toml --locked -p device-hub-ffi -p ictl-ax --lib -- --test-threads=1`.

On a development phone, test a disposable field with accented characters, Japanese, emoji and a string longer than 32 bytes. Check the entire value, including any duplicate or stray characters. In an isolated test build, fail one keyboard delivery before writing it. Verify the input revision changes, the same session returns to ready with a new frame, and only a new command produces input. Switch between Calculator and Clock during a call and verify that controls only resume after new frames. Remove fault injection before installing the candidate.
