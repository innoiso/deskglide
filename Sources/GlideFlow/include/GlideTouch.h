#pragma once
#include <stdint.h>

// One state per touch surface. Coordinates are the centroid in phone points / dp.
// A sample with zero contacts finishes a gesture. A negative count cancels it.
typedef struct {
    int count, two, blocked, moved, held;
    int64_t started, sent;
    double x, y;
} GlideTouch;

typedef enum {
    GLIDE_TOUCH_NONE, GLIDE_TOUCH_MOVE, GLIDE_TOUCH_LEFT, GLIDE_TOUCH_RIGHT,
    GLIDE_TOUCH_DRAG, GLIDE_TOUCH_UP, GLIDE_TOUCH_SCROLL
} GlideTouchAction;
typedef struct {
    GlideTouchAction action;
    double dx, dy;
} GlideTouchEvent;

#define GLIDE_HOLD_MS 340
GlideTouchEvent glide_touch(GlideTouch *s, int count, double x, double y, int64_t ms);
