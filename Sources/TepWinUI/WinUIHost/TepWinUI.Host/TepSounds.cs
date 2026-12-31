using Microsoft.UI.Dispatching;
using TepWinUI.Core;
using Windows.Media.Core;
using Windows.Media.Playback;

namespace TepWinUI.Host;

/// <summary>Plays the app's sounds (NSSound and AVAudioPlayer in Swift), each with a player of its own.</summary>
internal static class TepSounds
{
    private static readonly Dictionary<ulong, MediaPlayer> Playing = new();

    /// <summary>Call it on the UI thread. <paramref name="ended"/> is called there for a sound that is over, with false if it couldn't be played.</summary>
    public static void Perform(TepWinUISound sound, Action<ulong, bool> ended)
    {
        switch (sound.Action)
        {
            case "play" when sound.Path is not null:
                Stop(sound.Id);
                Play(sound, ended);
                break;
            case "stop":
                Stop(sound.Id);
                break;
            case "volume" when Playing.TryGetValue(sound.Id, out var playing):
                playing.Volume = sound.Volume;
                break;
        }
    }

    private static void Play(TepWinUISound sound, Action<ulong, bool> ended)
    {
        var player = new MediaPlayer { AutoPlay = false, Volume = sound.Volume, IsLoopingEnabled = sound.Loops < 0 };
        player.CommandManager.IsEnabled = false; // the system's media keys and overlay are for music and films
        var left = sound.Loops;
        var queue = DispatcherQueue.GetForCurrentThread();
        // The player tells of these on a thread of its own.
        player.MediaOpened += (_, _) => OnUI(() =>
        {
            if (sound.Position > 0) player.PlaybackSession.Position = TimeSpan.FromSeconds(sound.Position);
            player.Play();
        });
        player.MediaEnded += (_, _) => OnUI(() =>
        {
            if (left-- > 0)
            {
                player.PlaybackSession.Position = TimeSpan.Zero;
                player.Play();
            }
            else End(true);
        });
        player.MediaFailed += (_, _) => OnUI(() => End(false));
        Playing[sound.Id] = player;
        player.Source = MediaSource.CreateFromUri(new Uri(Path.GetFullPath(sound.Path!)));

        // Nothing for one that was stopped or started anew meanwhile.
        void OnUI(Action action) => queue.Enqueue(() =>
        {
            if (Playing.GetValueOrDefault(sound.Id) == player) action();
        });
        void End(bool isWhole)
        {
            Stop(sound.Id);
            ended(sound.Id, isWhole);
        }
    }

    private static void Stop(ulong id)
    {
        if (Playing.Remove(id, out var player)) player.Dispose();
    }
}
