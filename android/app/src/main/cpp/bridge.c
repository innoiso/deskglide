#include <jni.h>
#include <stdint.h>
#include "GlideFlow.h"

enum { SIZE = GLIDE_SIDE * GLIDE_SIDE };

JNIEXPORT jboolean JNICALL Java_com_innoiso_deskglide_Optics_sample(
    JNIEnv *env, jclass cls, jobject plane, jint width, jint height, jint stride, jbyteArray target) {
    (void)cls;
    const uint8_t *data = (*env)->GetDirectBufferAddress(env, plane);
    jlong capacity = (*env)->GetDirectBufferCapacity(env, plane);
    if (!data || width < GLIDE_SIDE || height < GLIDE_SIDE || width > 8192 || height > 8192 ||
        stride < width || stride > 16384 || capacity < (jlong)(height-1)*stride+width ||
        (*env)->GetArrayLength(env, target) != SIZE) return JNI_FALSE;
    uint8_t buf[SIZE];
    if (!glide_sample(data, width, height, stride, buf)) return JNI_FALSE;
    (*env)->SetByteArrayRegion(env, target, 0, SIZE, (const jbyte *)buf);
    return JNI_TRUE;
}

JNIEXPORT void JNICALL Java_com_innoiso_deskglide_Optics_match(
    JNIEnv *env, jclass cls, jbyteArray previous, jbyteArray next, jdoubleArray output) {
    (void)cls;
    if ((*env)->GetArrayLength(env, previous) != SIZE || (*env)->GetArrayLength(env, next) != SIZE ||
        (*env)->GetArrayLength(env, output) != 8) {
        (*env)->ThrowNew(env, (*env)->FindClass(env, "java/lang/IllegalArgumentException"), "Invalid frame shape");
        return;
    }
    uint8_t a[SIZE], b[SIZE];
    (*env)->GetByteArrayRegion(env, previous, 0, SIZE, (jbyte *)a);
    (*env)->GetByteArrayRegion(env, next, 0, SIZE, (jbyte *)b);
    GlideEstimate e = glide_estimate(a, b);
    const jdouble values[] = {e.code, e.dx, e.dy, e.confidence, e.brightness, e.detail, e.contrast, e.margin};
    (*env)->SetDoubleArrayRegion(env, output, 0, 8, values);
}

JNIEXPORT jint JNICALL Java_com_innoiso_deskglide_TouchSurface_stateSize(
    JNIEnv *env, jclass cls) {
    (void)env;
    (void)cls;
    return sizeof(GlideTouch);
}

JNIEXPORT jint JNICALL Java_com_innoiso_deskglide_TouchSurface_update(
    JNIEnv *env, jclass cls, jbyteArray state, jint count, jdouble x, jdouble y,
    jlong time, jdoubleArray delta) {
    (void)cls;
    GlideTouch touch;
    if ((*env)->GetArrayLength(env, state) != sizeof(touch) ||
        (*env)->GetArrayLength(env, delta) != 2) return GLIDE_TOUCH_NONE;
    (*env)->GetByteArrayRegion(env, state, 0, sizeof(touch), (jbyte *)&touch);
    GlideTouchEvent event = glide_touch(&touch, count, x, y, time);
    (*env)->SetByteArrayRegion(env, state, 0, sizeof(touch), (const jbyte *)&touch);
    const jdouble result[] = {event.dx, event.dy};
    (*env)->SetDoubleArrayRegion(env, delta, 0, 2, result);
    return event.action;
}
