using System.Runtime.InteropServices.JavaScript;
using System.Runtime.Versioning;

namespace KernalCity.Web.Interop;

/// <summary>Bindings to <c>wwwroot/js/c64.js</c> (module name "c64"). Call <see cref="ImportAsync"/> first.</summary>
[SupportedOSPlatform("browser")]
public static partial class C64Js
{
    public const string ModuleName = "c64";

    private static Task? _import;

    /// <summary>Imports the module. <paramref name="moduleUrl"/> must be absolute.</summary>
    public static Task ImportAsync(string moduleUrl) => _import ??= JSHost.ImportAsync(ModuleName, moduleUrl);

    // ---- video
    [JSImport("attachCanvas", ModuleName)]
    public static partial void AttachCanvas(string canvasId, int width, int height);

    /// <summary>Draws one RGBA frame (width * height * 4 bytes) on the attached canvas.</summary>
    [JSImport("presentFrame", ModuleName)]
    public static partial void PresentFrame([JSMarshalAs<JSType.MemoryView>] Span<byte> rgba);

    // ---- audio
    /// <summary>
    /// Makes the AudioContext and the worklet and returns the sample rate. The context can stay suspended until
    /// the first user gesture (browser rule); this call does not wait for it.
    /// </summary>
    [JSImport("audioStart", ModuleName)]
    [return: JSMarshalAs<JSType.Promise<JSType.Number>>]
    public static partial Task<int> AudioStart();

    [JSImport("audioState", ModuleName)]
    public static partial string AudioState();

    /// <summary>Queues little-endian 16-bit mono PCM at the context sample rate.</summary>
    [JSImport("audioWrite", ModuleName)]
    public static partial void AudioWrite([JSMarshalAs<JSType.MemoryView>] Span<byte> pcm16);

    [JSImport("audioClear", ModuleName)]
    public static partial void AudioClear();

    // ---- input
    /// <summary>Routes document key events to <paramref name="onKey"/>(code, isDown) while <paramref name="focusElementId"/> has focus; the callback returns true to swallow the event.</summary>
    [JSImport("attachInput", ModuleName)]
    public static partial void AttachInput(string focusElementId,
        [JSMarshalAs<JSType.Function<JSType.String, JSType.Boolean, JSType.Boolean>>] Func<string, bool, bool> onKey,
        [JSMarshalAs<JSType.Function>] Action onBlur);

    [JSImport("detachInput", ModuleName)]
    public static partial void DetachInput();

    [JSImport("focusElement", ModuleName)]
    public static partial void FocusElement(string id);

    /// <summary>
    /// The first key, click or touch starts the sound and makes <paramref name="stageId"/> full screen.
    /// After that, the key F and the button <paramref name="buttonId"/> change between full screen and window.
    /// </summary>
    [JSImport("attachGestures", ModuleName)]
    public static partial void AttachGestures(string stageId, string buttonId);

    // ---- loop
    [JSImport("startLoop", ModuleName)]
    [return: JSMarshalAs<JSType.Promise<JSType.Void>>]
    public static partial Task StartLoop([JSMarshalAs<JSType.Function<JSType.Number>>] Action<double> fallbackTick);

    [JSImport("stopLoop", ModuleName)]
    public static partial void StopLoop();
}
