using Tedd.Commodore.Emulator.C64;
using Tedd.Commodore.Hosting;

namespace KernalCity.Web;

/// <summary>The keys of the page: the joystick in port 2 on the arrow keys and on WASD, fire, and SPACE.</summary>
public static class GameKeys
{
    public static KeyBindings Create()
    {
        var b = KeyBindings.CreateDefault();
        b.Clear();
        void J(JoystickInput input, params string[] codes)
        {
            foreach (var code in codes) b.Set(code, InputAction.ForJoystick(2, input));
        }
        J(JoystickInput.Up, "ArrowUp", "KeyW", "Numpad8");
        J(JoystickInput.Down, "ArrowDown", "KeyS", "Numpad2");
        J(JoystickInput.Left, "ArrowLeft", "KeyA", "Numpad4");
        J(JoystickInput.Right, "ArrowRight", "KeyD", "Numpad6");
        J(JoystickInput.Fire, "ShiftLeft", "ShiftRight", "KeyX", "Enter", "Numpad0");
        b.Set("Space", InputAction.ForKey(C64Key.Space));
        return b;
    }
}
