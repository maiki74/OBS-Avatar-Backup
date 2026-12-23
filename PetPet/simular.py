from math import cos, pi, sin
from pathlib import Path

from PIL import Image

HERE = Path(__file__).resolve().parent
FPS = 60
DURATION = 7.2
PERIOD = 0.98
SPEED = 1.46 / PERIOD
HEAD_BOUNDS = ((-54, 54), (-60, 42), (-0.25, 0.25))
HAND_BOUNDS = ((120, 550), (-180, 230), (-0.55, 0.55))
TORSO_BOUNDS = ((-54, 54), (-42, 42))


def smooth(start, end, time):
    u = max(0, min(1, (time - start) / (end - start)))
    return u * u * (3 - 2 * u)


def simulate():
    x, y, angle = 0, 0, 0
    vx, vy, spin = 0, 0, 0
    bounce, bounce_speed = 0, 0
    torso_y, torso_vy = 0, 0
    dt = 1 / (FPS * 4)
    for step in range(round(DURATION / dt) + 1):
        t = step * dt
        arrive = smooth(0.05, 0.76, t)
        release = smooth(5.62, 6.31, t)
        drag = smooth(0.57, 1.09, t) * (1 - smooth(5.6, 5.94, t))
        wave = 2 * pi * (t - 0.76) / PERIOD - pi * 0.75
        orbit_x, orbit_y = cos(wave), sin(wave)

        # Drag drives the neck springs laterally and in rotation, with no vertical impact.
        vx += (76 * SPEED**2 * (27 * orbit_x * drag - x) - 8.5 * SPEED * vx) * dt
        vy += (82 * SPEED**2 * (13 * orbit_y * drag - y) - 8 * SPEED * vy) * dt
        spin += (66 * SPEED**2 * (0.103 * sin(wave + 0.11) * drag - angle) - 6.4 * SPEED * spin) * dt
        x, y, angle = x + vx * dt, y + vy * dt, angle + spin * dt

        # A short upward impulse adds recoil while the palm follows the approved orbit.
        lift = max(0, -sin(wave + 0.75)) ** 8 * drag
        bounce_speed += (SPEED**2 * (-4200 * lift - 145 * bounce) - 2.9 * SPEED * bounce_speed) * dt
        bounce += bounce_speed * dt
        head_x = 1.25 * x
        head_y = 1.20 * y + bounce
        tilt = 1.36 * angle
        # The body follows the sway; the impact rebound stays mostly in the head.
        torso_vy += (180 * SPEED**2 * (1.20 * y + 0.25 * bounce - torso_y) - 12 * SPEED * torso_vy) * dt
        torso_y += torso_vy * dt

        if step % 4 == 0:
            settle = 1 - smooth(6.87, DURATION, t)
            head = (head_x * settle, head_y * settle, tilt * settle)
            torso = (head[0], torso_y * settle)

            # Use the same pose as the renderer so the palm stays seated through each rebound.
            local_x, local_y = 38 * orbit_x, 113 - 449 + 38 * orbit_y
            hx, hy, rotation = head
            contact_x = 300 + hx + cos(rotation)*local_x - sin(rotation)*local_y
            contact_y = 449 + hy + sin(rotation)*local_x + cos(rotation)*local_y
            hand_x = 204 + (contact_x - 204) * arrive + 117 * release
            hand_y = -130 + (contact_y + 130) * arrive - 250 * release
            wrist = -0.16 * (1 - arrive) + rotation * 0.60 + 0.085 * orbit_y * drag + 0.24 * release
            visible = smooth(0.15, 0.57, t) * (1 - smooth(5.94, 6.31, t))
            yield head, (hand_x, hand_y, wrist), visible, torso


def encode(values, bounds):
    result = []
    for value, (low, high) in zip(values, bounds, strict=True):
        assert low <= value <= high, (value, low, high)
        result.append(round(255 * (value - low) / (high - low)))
    return tuple(result)


def build():
    """Generate the motion texture read by the OBS filter."""
    keys = list(simulate())
    assert len(keys) == round(DURATION * FPS) + 1
    assert keys[round(5.5 * FPS)][2] == 1
    assert keys[round(6.4 * FPS)][2] == 0
    assert 35 < max(abs(head[0]) for head, _, _, _ in keys) < 39
    assert -57 < min(head[1] for head, _, _, _ in keys) < -50
    assert max(abs(head[2]) for head, _, _, _ in keys) > 0.16
    assert max(abs(head[2]) for head, _, _, _ in keys[round(5.94 * FPS):]) > 0.015
    assert all(head[0] == torso[0] for head, _, _, torso in keys)
    assert max(abs(head[1] - torso[1]) for head, _, _, torso in keys) > 20
    assert keys[-1][0] == (0, 0, 0) and keys[-1][2] == 0
    assert keys[-1][3] == (0, 0)
    animation = Image.new("RGB", (len(keys), 4))
    for column, (head, hand, visible, torso) in enumerate(keys):
        animation.putpixel((column, 0), encode(head, HEAD_BOUNDS))
        animation.putpixel((column, 1), encode(hand, HAND_BOUNDS))
        animation.putpixel((column, 2), (0, round(visible * 255), 0))
        animation.putpixel((column, 3), (*encode(torso, TORSO_BOUNDS), 0))
    animation.save(HERE / "movimento.png")


if __name__ == "__main__":
    build()
