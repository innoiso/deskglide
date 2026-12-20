#include "GlideTouch.h"
#include <math.h>

GlideTouchEvent glide_touch(GlideTouch *s, int count, double x, double y, int64_t ms) {
    GlideTouchEvent out = {0};
    if (count <= 0 || !isfinite(x) || !isfinite(y)) {
        if (s->held) out.action = GLIDE_TOUCH_UP;
        else if (count == 0 && !s->blocked && !s->moved && s->count > 0 &&
                 ms >= s->started && ms - s->started < GLIDE_HOLD_MS)
            out.action = s->two ? GLIDE_TOUCH_RIGHT : GLIDE_TOUCH_LEFT;
        *s = (GlideTouch){0};
        return out;
    }
    if (!s->count) s->started = s->sent = ms;
    if (count > 2 || ms < s->started || ms < s->sent || (s->held && count != 1)) {
        if (s->held) out.action = GLIDE_TOUCH_UP;
        s->held = 0;
        s->blocked = 1;
    }
    if (s->blocked) return out;
    if (s->count != count) {
        // Never interpret the jump in centroid as a pointer delta. After two
        // fingers touched, lifting just one mustn't move the mouse or click.
        s->count = count;
        s->two |= count == 2;
        s->x = x;
        s->y = y;
        return out;
    }
    if (s->two && count == 1) return out;
    double dx = x - s->x, dy = y - s->y;
    double length = hypot(dx, dy);
    if (!s->held && !s->moved && length < 5) {
        if (!s->two && ms - s->started >= GLIDE_HOLD_MS) {
            s->held = 1;
            s->x = x;
            s->y = y;
            out.action = GLIDE_TOUCH_DRAG;
        }
        return out;
    }
    s->moved = 1;
    // Accumulate high refresh rate samples so even 240 Hz stays comfortably
    // below the Mac packet limit, including idle pulses and button events.
    if (length == 0 || ms - s->sent < 9) return out;
    if (s->two) {
        double wheel = round(-1.35 * dy);
        if (wheel == 0) return out;
        out.action = GLIDE_TOUCH_SCROLL;
        out.dy = fmin(80, fmax(-80, wheel));
        s->y -= out.dy / 1.35;
        if (fabs(wheel) > 80) s->y = y;
    } else {
        // Small corrections are precise. A flick traverses a desktop quickly.
        double speed = length / fmax(8, (double)(ms - s->sent));
        double gain = fmin(96 / length, 1.5 + fmin(3.1, speed * 2.4));
        out.action = GLIDE_TOUCH_MOVE;
        out.dx = dx * gain;
        out.dy = dy * gain;
        s->y = y;
    }
    s->x = x;
    s->sent = ms;
    return out;
}
