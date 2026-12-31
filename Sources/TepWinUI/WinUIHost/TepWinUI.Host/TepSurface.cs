using System.Runtime.CompilerServices;
using System.Runtime.InteropServices;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using TepWinUI.Core;

namespace TepWinUI.Host;

/// <summary>
/// What the app's library draws on with the graphics processor, as <c>GPUView</c> of TepWebGPU does. It draws on a thread of
/// its own, and the window's has nothing to do for a frame.
/// </summary>
internal sealed unsafe class TepSurface
{
    // A panel shows a pixel as a point, so it is as large as its pixels are many, and scaled down.
    private readonly Canvas _view = new();
    private readonly SwapChainPanel _panel = new();
    private readonly ScaleTransform _scale = new();
    private readonly Microsoft.UI.Dispatching.DispatcherQueue _queue;
    private GCHandle _self;
    private nint _native;
    private long _content, _surface;
    private XamlRoot? _root;

    // The library's, as addresses.
    private delegate* unmanaged[Cdecl]<long, nint, nint, delegate* unmanaged[Cdecl]<nint, void>, long> _start;
    private delegate* unmanaged[Cdecl]<long, void> _connect;
    private delegate* unmanaged[Cdecl]<long, int, int, void> _resize;
    private delegate* unmanaged[Cdecl]<long, int, void> _hide;
    private delegate* unmanaged[Cdecl]<long, void> _stop;

    private TepSurface()
    {
        _panel.RenderTransform = _scale;
        _view.Children.Add(_panel);
        _queue = _view.DispatcherQueue;
        _view.Loaded += (_, _) => Start();
        _view.Unloaded += (_, _) => { if (!_view.IsLoaded) Stop(); }; // it also comes after a move to another parent
        _view.SizeChanged += (_, _) => Resize();
    }

    public static TepWinUINativeViews.NativeView Make()
    {
        var surface = new TepSurface();
        return new(surface._view, surface.Update, surface.Stop);
    }

    private void Update(IReadOnlyDictionary<string, string> data)
    {
        if (!data.TryGetValue("content", out var text) || !long.TryParse(text, out var content) || content == _content) return;
        if (data.GetValueOrDefault("functions")?.Split(' ').Select(nint.Parse).ToArray() is not [var start, var connect, var resize, var hide, var stop]) return;
        Stop();
        _start = (delegate* unmanaged[Cdecl]<long, nint, nint, delegate* unmanaged[Cdecl]<nint, void>, long>)start;
        _connect = (delegate* unmanaged[Cdecl]<long, void>)connect;
        _resize = (delegate* unmanaged[Cdecl]<long, int, int, void>)resize;
        _hide = (delegate* unmanaged[Cdecl]<long, int, void>)hide;
        _stop = (delegate* unmanaged[Cdecl]<long, void>)stop;
        _content = content;
        if (_view.IsLoaded) Start();
    }

    private void Start()
    {
        if (_surface != 0 || _content == 0) return;
        var id = new Guid("63aad0b8-7c24-40ff-85a8-640d944cc325"); // ISwapChainPanelNative
        Marshal.ThrowExceptionForHR(Marshal.QueryInterface(((WinRT.IWinRTObject)_panel).NativeObject.ThisPtr, in id, out _native));
        _self = GCHandle.Alloc(this);
        _surface = _start(_content, _native, GCHandle.ToIntPtr(_self), &WantsConnection);
        if (_surface == 0)
        {
            Release();
            return;
        }
        _root = _view.XamlRoot;
        _root.Changed += RootChanged;
        RootChanged(_root, null);
    }

    private void Stop()
    {
        if (_surface == 0) return;
        _root!.Changed -= RootChanged;
        _stop(_surface);
        _surface = 0;
        // The last frame is of no use, and takes memory.
        ((delegate* unmanaged[Stdcall]<nint, nint, int>)(*(void***)_native)[3])(_native, 0); // SetSwapChain
        Release();
    }

    private void Release()
    {
        Marshal.Release(_native);
        _self.Free();
    }

    private void RootChanged(XamlRoot root, XamlRootChangedEventArgs? _)
    {
        _hide(_surface, root.IsHostVisible ? 0 : 1);
        Resize();
    }

    private void Resize()
    {
        if (_surface == 0) return;
        var scale = _view.XamlRoot.RasterizationScale;
        var (width, height) = ((int)Math.Round(_view.ActualWidth * scale), (int)Math.Round(_view.ActualHeight * scale));
        (_panel.Width, _panel.Height) = (width, height);
        _scale.ScaleX = _scale.ScaleY = 1 / scale;
        _resize(_surface, width, height);
    }

    /// <summary>On the thread that draws.</summary>
    [UnmanagedCallersOnly(CallConvs = [typeof(CallConvCdecl)])]
    private static void WantsConnection(nint context)
    {
        if (GCHandle.FromIntPtr(context).Target is not TepSurface surface) return;
        surface._queue.Enqueue(() => { if (surface._surface != 0) surface._connect(surface._surface); });
    }
}
