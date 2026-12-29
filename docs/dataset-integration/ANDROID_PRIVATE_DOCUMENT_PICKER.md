# Android private document picker (inactive adapter)
This draft does not wire the product composer. It is intended for the unified
Tutor attachment only after exact integration review. The Dart caller must
bind the invocation to the current UserLease/generation and discard stale
results before parsing or showing them. Map a cancellation to no change and
finite platform/format errors to the existing local document error UI.

Android uses ACTION_OPEN_DOCUMENT with OPENABLE and TXT/DOCX MIME hints.
Provider metadata is untrusted; basename and byte cap are checked independently.
The direct ContentResolver stream stays on one worker, with a 15-second UI
deadline and best-effort provider cancellation. If a provider ignores
cancellation, that worker remains busy until it actually returns; no second
read is admitted. Activity teardown cancels and invalidates the pending result.
Request codes are unique within the process, and mismatched chooser callbacks
are discarded. An interrupted/recreated Activity does not restore a selected
file. The app does not ask for a persistent URI grant, copy to cache, create a
file, access broad storage, delete a user file, or output source/provider
details in an error. The selected document provider may itself be a cloud
provider chosen by the user; this is not an app upload to an AI service.

Only the exact result map {filename, bytes} crosses the dedicated platform
channel, capped at 256 KiB. Nothing is sent to Supabase, Gemini, DeepSeek or
other application network services. The parser still validates actual TXT
UTF-8 / DOCX container content. Android PDF and iOS are not supported by this
adapter.

Verification: JVM bounded-stream tests and Dart channel tests, Android debug
APK compile. Physical Android chooser, process-death behavior and real
provider URI tests require separate device/emulator acceptance; no physical
device result is claimed by this draft.
