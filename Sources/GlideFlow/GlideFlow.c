#include "GlideFlow.h"
#include <math.h>
#include <stdlib.h>

// A desk is locally planar. Track one translation, validating it in four
// quadrants to reject rotation, tilt, changing depth and partial occlusion.
enum { N = GLIDE_SIDE, H = N/2, Q = N/4, R = 8 };

int glide_sample(const uint8_t *src, int width, int height, int stride, uint8_t *out) {
    if (!src || !out || width < N || height < N || stride < width) return 0;
    int s = (width < height ? width : height) / N;
    int x0 = (width - s*N)/2, y0 = (height - s*N)/2;
    // Box filter before subsampling. Avoid aliasing from fine print.
    for (int y=0; y<N; ++y) {
        for (int x=0; x<N; ++x) {
            unsigned sum = 0;
            for (int j=0; j<s; ++j) {
                const uint8_t *row = src + (y0+y*s+j)*stride + x0 + x*s;
                for (int i=0; i<s; ++i) sum += row[i];
            }
            out[y*N+x] = (uint8_t)((sum+s*s/2)/(s*s));
        }
    }
    return 1;
}

static void reduce(const uint8_t *a, int n, uint8_t *out) {
    for (int y=0; y<n; y+=2)
        for (int x=0; x<n; x+=2) {
            const uint8_t *p = a + y*n+x;
            *out++ = (p[0]+p[1]+p[n]+p[n+1]+2)/4;
        }
}

// Zero-mean normalized cross-correlation resists changes in exposure.
static double score(const uint8_t *a, const uint8_t *b, int n, int x0, int y0,
                    int w, int step, int dx, int dy) {
    int sa=0, sb=0, aa=0, bb=0, ab=0, count=0;
    for (int y=y0; y<y0+w; y+=step) {
        const uint8_t *pa=a+y*n, *pb=b+(y+dy)*n;
        for (int x=x0; x<x0+w; x+=step) {
            int u=pa[x], v=pb[x+dx];
            sa+=u; sb+=v; aa+=u*u; bb+=v*v; ab+=u*v; ++count;
        }
    }
    double va=(double)count*aa-(double)sa*sa, vb=(double)count*bb-(double)sb*sb;
    if (va <= 0 || vb <= 0) return -1;
    return ((double)count*ab-(double)sa*sb)/sqrt(va*vb);
}

static double refine(const uint8_t *a, const uint8_t *b, int n, int x0, int y0,
                     int w, int step, int radius, int *x, int *y) {
    double best=-2;
    int cx=*x, cy=*y;
    for (int j=cy-radius; j<=cy+radius; ++j)
        for (int i=cx-radius; i<=cx+radius; ++i) {
            double value=score(a,b,n,x0,y0,w,step,i,j);
            if (value > best) { best=value; *x=i; *y=j; }
        }
    return best;
}

static double subpixel(double l, double m, double r) {
    double d=2*m-l-r;
    if (d < 0.0001) return 0;
    return fmin(0.5,fmax(-0.5,0.5*(r-l)/d));
}


// The flashlight is attached to the phone, so its reflection stays still
// when the desk moves. Whiten local contrast with a rolling 21x21 box.
// Keep the original light/detail measurements for quality checks and UI.
static void normalize(const uint8_t *in, uint8_t *out) {
    enum { radius = 10 };
    int col[N] = {0}, col2[N] = {0};
    for (int y=0; y<N; ++y) {
        int low=y-radius, high=y+radius;
        if (y==0) {
            for (int j=0;j<radius;++j) for (int x=0;x<N;++x) {
                int v=in[j*N+x]; col[x]+=v; col2[x]+=v*v;
            }
        }
        if (high<N) for (int x=0;x<N;++x) {
            int v=in[high*N+x]; col[x]+=v; col2[x]+=v*v;
        }
        if (low>0) for (int x=0;x<N;++x) {
            int v=in[(low-1)*N+x]; col[x]-=v; col2[x]-=v*v;
        }
        int h=(high<N ? high : N-1)-(low>0 ? low : 0)+1;
        int s=0, sq=0;
        for (int i=0;i<radius;++i) { s+=col[i]; sq+=col2[i]; }
        for (int x=0;x<N;++x) {
            int left=x-radius, right=x+radius;
            if (right<N) { s+=col[right]; sq+=col2[right]; }
            if (left>0) { s-=col[left-1]; sq-=col2[left-1]; }
            int w=(right<N ? right : N-1)-(left>0 ? left : 0)+1;
            float inv=1.0f/(float)(w*h), mean=s*inv;
            float variance=fmaxf(0,sq*inv-mean*mean);
            float v=(in[y*N+x]-mean)*50.0f/sqrtf(variance+20.0f);
            out[y*N+x]=(uint8_t)fminf(255,fmaxf(0,128.5f+v));
        }
    }
}

// Jointly refine both coordinates on diagonal grain. Fitting two isolated
// one-dimensional peaks biases motion along the direction of the texture.
static void optical_step(const uint8_t *a, const uint8_t *b, GlideEstimate *e) {
    double startX=e->dx, startY=e->dy;
    for (int iteration=0; iteration<4; ++iteration) {
        int ix=(int)floor(e->dx), iy=(int)floor(e->dy);
        double tx=e->dx-ix, ty=e->dy-iy;
        double xx=0,xy=0,yy=0,xt=0,yt=0;
        for (int y=36; y<N-36; y++) for (int x=36; x<N-36; x++) {
            const uint8_t *p=a+y*N+x, *q=b+(y+iy)*N+x+ix;
            double t=(1-ty)*((1-tx)*q[0]+tx*q[1])+ty*((1-tx)*q[N]+tx*q[N+1])-p[0];
            double gx=(p[1]-p[-1])*0.5, gy=(p[N]-p[-N])*0.5;
            double weight=1.0/(1+t*t/1600);
            xx+=weight*gx*gx; xy+=weight*gx*gy; yy+=weight*gy*gy;
            xt+=weight*gx*t; yt+=weight*gy*t;
        }
        double det=xx*yy-xy*xy;
        if (det<1 || det<0.003*(xx+yy)*(xx+yy)) return;
        double u=(xy*yt-yy*xt)/det, v=(xy*xt-xx*yt)/det;
        if (fabs(e->dx+u-startX)>1.25 || fabs(e->dy+v-startY)>1.25) return;
        e->dx+=u; e->dy+=v;
        if (u*u+v*v<0.0001) break;
    }
}

GlideEstimate glide_estimate(const uint8_t *a, const uint8_t *b) {
    GlideEstimate e={0};
    double sum=0, sq=0, xx=0, yy=0, xy=0;
    for (int y=1; y<N-1; y+=2)
        for (int x=1; x<N-1; x+=2) {
            const uint8_t *p=b+y*N+x;
            double v=p[0], gx=p[1]-p[-1], gy=p[N]-p[-N];
            sum+=v; sq+=v*v; xx+=gx*gx; yy+=gy*gy; xy+=gx*gy;
        }
    const int count=(H-1)*(H-1);
    e.brightness=sum/count;
    e.contrast=sqrt(fmax(0,sq/count-e.brightness*e.brightness));
    // Small eigenvalue of the structure tensor. A single edge is not enough.
    e.detail=sqrt(fmax(0,(xx+yy-hypot(xx-yy,2*xy))/(2*count)));
    if (e.brightness < 14) { e.code=GLIDE_DARK; return e; }
    if (e.brightness > 243) { e.code=GLIDE_BRIGHT; return e; }
    if (e.contrast < 5.5 || e.detail < 1.6) { e.code=GLIDE_FLAT; return e; }

    uint8_t a_norm[N*N], b_norm[N*N];
    normalize(a,a_norm); normalize(b,b_norm);
    a=a_norm; b=b_norm;
    uint8_t ah[H*H], bh[H*H], aq[Q*Q], bq[Q*Q];
    reduce(a,N,ah); reduce(b,N,bh); reduce(ah,H,aq); reduce(bh,H,bq);
    int dx=0, dy=0;
    double scores[2*R+1][2*R+1], peak=-2, alternative=-2;
    for (int y=-R; y<=R; ++y)
        for (int x=-R; x<=R; ++x) {
            double c=score(aq,bq,Q,R,R,Q-2*R,1,x,y);
            scores[y+R][x+R]=c;
            if (c>peak) { peak=c; dx=x; dy=y; }
        }
    for (int y=-R; y<=R; ++y)
        for (int x=-R; x<=R; ++x)
            if (abs(y-dy)>1 || abs(x-dx)>1)
                alternative=fmax(alternative,scores[y+R][x+R]);
    e.margin=peak-alternative;
    if (peak < 0.30 || e.margin < 0.035) { e.code=GLIDE_AMBIGUOUS; return e; }

    dx*=2; dy*=2;
    refine(ah,bh,H,20,20,40,1,3,&dx,&dy);
    dx*=2; dy*=2;
    // The 42-pixel guard includes search, refinement and quadrant radii.
    e.confidence=refine(a,b,N,42,42,76,1,2,&dx,&dy);
    if (e.confidence < 0.58 || abs(dx)>32 || abs(dy)>32) {
        e.code=GLIDE_UNSTABLE; return e;
    }
    int usable=0, agree=0;
    for (int j=0; j<2; ++j) for (int i=0; i<2; ++i) {
        int x=dx, y=dy;
        double c=refine(a,b,N,36+44*i,36+44*j,44,1,2,&x,&y);
        if (c<0.52) continue;
        ++usable;
        e.disagreement=fmax(e.disagreement,hypot(x-dx,y-dy));
        if (abs(x-dx)<=1 && abs(y-dy)<=1) ++agree;
    }
    if (usable<3 || agree<3) { e.code=GLIDE_UNSTABLE; return e; }
    double center=score(a,b,N,42,42,76,1,dx,dy);
    e.dx=dx+subpixel(score(a,b,N,42,42,76,1,dx-1,dy),center,score(a,b,N,42,42,76,1,dx+1,dy));
    e.dy=dy+subpixel(score(a,b,N,42,42,76,1,dx,dy-1),center,score(a,b,N,42,42,76,1,dx,dy+1));
    optical_step(a,b,&e);
    return e;
}
