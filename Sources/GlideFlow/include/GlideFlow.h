#pragma once
#include <stdint.h>
#define GLIDE_SIDE 160

typedef struct {
    double dx, dy, confidence, brightness, contrast, detail, margin, disagreement;
    int code;
} GlideEstimate;

enum { GLIDE_OK, GLIDE_DARK, GLIDE_BRIGHT, GLIDE_FLAT, GLIDE_AMBIGUOUS, GLIDE_UNSTABLE };

// Compute one central square from an 8-bit luma plane with padded rows.
int glide_sample(const uint8_t *src, int width, int height, int stride, uint8_t *out);
GlideEstimate glide_estimate(const uint8_t *previous, const uint8_t *current);

#include "GlideTouch.h"
