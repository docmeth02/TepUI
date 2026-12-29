# Speed

How long TepUI's core takes for a change on a screen with a thousand rows: from the event until the widgets that change are
known. The host's own work (layout and drawing) isn't in it. The median of 40 changes is printed.

```bash
swift run -c release --package-path Tools/speed
```

Times differ between machines, and between a busy and an idle one. To compare two versions, run both one after the other on the
same machine. What doesn't differ is how many views are made again and how many widgets change: `WorkPerChangeTests` checks those.
