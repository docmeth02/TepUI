using System.Collections.Concurrent;
using System.Runtime.InteropServices;

namespace TepWinUI.Harness;

/// <summary>Hears what a window has screen readers say, the way that they do: as a client of UI Automation.</summary>
internal sealed class AnnouncementListener
{
    public ConcurrentQueue<string> Heard { get; } = new();

    /// <summary>Starts to listen to a window. Not on the window's own thread, which has to answer.</summary>
    public static Task<AnnouncementListener> StartAsync(nint window) => Task.Run(() =>
    {
        var listener = new AnnouncementListener();
        var automation = Marshal.GetIUnknownForObject(Activator.CreateInstance(Type.GetTypeFromCLSID(new("e22ad333-b25f-460c-83d0-0581107395c9"))!)!);
        Marshal.ThrowExceptionForHR(Marshal.QueryInterface(automation, new("25F700C8-D816-4057-A9DC-3CBDEE77E256"), out var automation5));
        // Places of the methods in IUIAutomation5, from UIAutomationClient.h.
        Marshal.ThrowExceptionForHR(Method<ElementFromHandle>(automation5, 6)(automation5, window, out var element));
        var handler = Marshal.GetComInterfaceForObject<Handler, INotificationHandler>(new Handler(listener.Heard));
        Marshal.ThrowExceptionForHR(Method<AddNotificationEventHandler>(automation5, 68)(automation5, element, 7, 0, handler)); // the whole tree
        return listener;
    });

    private static T Method<T>(nint of, int place) where T : Delegate =>
        Marshal.GetDelegateForFunctionPointer<T>(Marshal.ReadIntPtr(Marshal.ReadIntPtr(of), place * nint.Size));

    private delegate int ElementFromHandle(nint self, nint window, out nint element);
    private delegate int AddNotificationEventHandler(nint self, nint element, int scope, nint cacheRequest, nint handler);

    [ComImport, Guid("C7CB2637-E6C2-4D0C-85DE-4948C02175C7"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface INotificationHandler
    {
        [PreserveSig]
        int HandleNotificationEvent(nint sender, int kind, int processing, [MarshalAs(UnmanagedType.BStr)] string? text, [MarshalAs(UnmanagedType.BStr)] string? activity);
    }

    [ComVisible(true)]
    private sealed class Handler(ConcurrentQueue<string> heard) : INotificationHandler
    {
        public int HandleNotificationEvent(nint sender, int kind, int processing, string? text, string? activity)
        {
            heard.Enqueue(text ?? "");
            return 0;
        }
    }
}
