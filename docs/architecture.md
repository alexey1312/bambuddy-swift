# How Layerbay is made

The logic is in a core without a user interface.
The structure follows [Reflex](https://shopify.engineering/reflex) from Shopify:
one model for each screen, one place that changes the state, and tests without a simulator.

```
 Bambuddy server ◄── BambuddyAPI ◄── BambuddyCore ◄─┬─ LayerbayUI     iPhone, iPad, Mac, Android
                     BambuddyDemo ──────┘           ├─ LayerbayTV     Apple TV
                                                    ├─ LayerbayWatch  Apple Watch
                                                    └─ LayerbayWidget widgets, Live Activity
```

The app for the iPhone, the iPad and the Mac shares the framework `LayerbayKit` with its extensions.
Without the framework, each extension has its own copy of the code,
and the download is about 10 MB larger.

- [Specification](../openspec/changes/layerbay-v0-1)
- [Specification of the MakerWorld import](../openspec/changes/makerworld-import)
- [Specification of the print start](../openspec/changes/print-start)
- [Specification of the progress outside the Android app](../openspec/changes/android-progress)
- [Specification of the picture and the buttons in a message](../openspec/changes/camera-messages)
- [Specification of the library and the virtual printer](../openspec/changes/models-and-virtual-printer)
- [Specification of the printer control](../openspec/changes/printer-control)
- [Specification of the widgets and the messages](../openspec/changes/outside-the-app)
- [Specification of the messages without a delay](../openspec/changes/instant-messages)
- [Specification of the messages on Android](../openspec/changes/android-messages)
- [Specification of the statistics, the spools and the care](../openspec/changes/records-and-care)
- [Design](design/DESIGN.md)
