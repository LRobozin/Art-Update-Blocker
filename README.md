# ART Update Blocker

A robust Magisk/KernelSU module designed to permanently block silent Android Runtime (ART) APEX updates.

It is built for reverse engineers, modders and security researchers who need a stable factory Android Runtime so their hooks do not randomly break.

## The Problem: Frida vs Silent APEX Updates
Starting with Android 12, Google moved the Android Runtime (ART) to the Mainline APEX update system. This means ART updates silently in the background via Google Play Services without requiring an OS update.

For normal users this is mostly invisible. For Frida-based workflows it can suddenly break hooks and destabilize runtime instrumentation.

When using [**Frida**](https://frida.re/) for runtime instrumentation and especially when targeting Unity games with [**frida-il2cpp-bridge**](https://github.com/vfsfitvnm/frida-il2cpp-bridge), you are exposed to a highly reactive environment. While silent Mainline updates change internal memory layouts and IL2CPP bindings without warning, **Frida + IL2CPP itself acts as a primary trigger**. Native crashes during hooking can activate Android's `CRASH_DEXOPT` mechanism, forcing an app recompilation that can cascade into invalidating ART artifacts entirely.

Beyond direct background updates and hooking-induced crashes, ART recompilation can also be silently triggered by:
* **Boot-Time Integrity Checks:** System daemons (`odrefresh` or `odsign`) detecting version mismatches or corrupted artifacts during boot.
* **System Modifications:** OTA updates or Magisk modules that alter system properties, framework JARs, or trigger ClassLoader Context mismatches.

Any of these triggers will abruptly change runtime internals, resulting in broken hooks, inconsistent behavior and crashes that require a manual ART rollback to restore a stable environment.

## The Solution
**ART Update Blocker** acts as an aggressive shield. It forces the system to use the factory-builtin ART module and continuously monitors and blocks any attempt by the system to download, stage, or mount a new version.

### Features
* **Real-Time Update Blocking:** Continuously monitors your system and deletes pending ART payloads in `/sessions`, `/decompressed` and `/pkg_staging` (Android 15+) before they can be applied.
* **Force Factory ART:** Clears out active or backup ART modules in `/data/apex/`, forcing `apexd` to use the original, stable ART version that shipped with your OS located in `/system/apex/`.
* **On-the-Fly Rollbacks:** If Android 13+ attempts a sneaky runtime ART remount, it instantly restores the previous stable state—no device reboot required.
* **Smart Network Blocking:** Cuts off access to Google's APEX update domains. It seamlessly integrates with **AdAway / Systemless Hosts** if you have them installed, or runs its own standalone blocker if you don't.
* **Activity Logging:** Keeps a clear, timestamped record of every blocked update attempt so you can easily verify what the module is doing behind the scenes.

## Compatibility
*   **Android Versions:** Android 12-15 (Android 16 compatibility is expected pending community testing).
*   **Root Solutions:** Magisk (officially tested on v29, likely compatible with v20.4+). KernelSU (KSU) and APatch are expected to work due to standard mount behavior.
*   **Network:** Fully compatible with AdAway and other systemless hosts-based blocking solutions (`/etc/hosts`).

## Installation
1. Download the latest `art_update_blocker.zip` from the Releases page.
2. Open your root manager (Magisk / KernelSU / APatch).
3. Go to the Modules tab and select **Install from storage**.
4. Flash the zip and **Reboot**.

*Note: First boot after installation may take longer as the system rebuilds ART artifacts using the factory-bundled runtime.*

## Monitoring / Logs
The module provides real-time forensic visibility of intercepted APEX activity.
To inspect logs via ADB or root terminal:

```bash
cat /data/adb/modules/art_update_blocker/blocker.log
```
## Contributing

This project is intentionally lightweight and focused on a single purpose: keeping the Android Runtime in a stable factory state. Because of that the codebase is kept minimal by design.

That said Android behavior can vary significantly across devices ROMs kernels and Android versions. Bug reports compatibility findings and optimization ideas are always appreciated.
