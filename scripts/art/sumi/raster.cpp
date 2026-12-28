// Orthographic, two-sided rest-coordinate pass for the offline Sumi baker.
// raster.py builds this shared library. All buffers belong to the caller.
#include <algorithm>
#include <cmath>
#include <cstddef>

#ifdef _WIN32
#define EXPORT __declspec(dllexport)
#else
#define EXPORT
#endif

extern "C" EXPORT void rasterize(
    const float *vertices, const int *faces, const float *rest, size_t face_count,
    int width, int height, float *depth, float *xyz) {
    for (size_t i = 0; i < face_count; ++i) {
        const size_t ia = 3u * size_t(faces[3*i]);
        const size_t ib = 3u * size_t(faces[3*i+1]);
        const size_t ic = 3u * size_t(faces[3*i+2]);
        const float *a = vertices+ia, *b = vertices+ib, *c = vertices+ic;
        const double ux = double(b[0])-a[0], uy = double(b[1])-a[1];
        const double vx = double(c[0])-a[0], vy = double(c[1])-a[1];
        const double det = ux*vy - uy*vx;
        if (det == 0 || !std::isfinite(det) ||
            !std::isfinite(a[2]) || !std::isfinite(b[2]) || !std::isfinite(c[2])) continue;

        // Clip before converting to integer, including entirely offscreen faces.
        const double left = std::max(.5, double(std::min({a[0],b[0],c[0]})));
        const double top = std::max(.5, double(std::min({a[1],b[1],c[1]})));
        const double right = std::min(width-.5, double(std::max({a[0],b[0],c[0]})));
        const double bottom = std::min(height-.5, double(std::max({a[1],b[1],c[1]})));
        if (right < left || bottom < top) continue;
        const int x0 = int(std::ceil(left-.5)), x1 = int(right-.5);
        const int y0 = int(std::ceil(top-.5)), y1 = int(bottom-.5);
        const double inv = 1.0/det;
        for (int y = y0; y <= y1; ++y) {
            const size_t row = size_t(y)*width;
            const double dy = y+.5-a[1];
            for (int x = x0; x <= x1; ++x) {
                const double dx = x+.5-a[0];
                const double wb = (dx*vy-dy*vx)*inv;
                const double wc = (dy*ux-dx*uy)*inv;
                const double wa = 1.0-wb-wc;
                // Include shared edges even with rounding at the last bit.
                if (wa < -1e-12 || wb < -1e-12 || wc < -1e-12) continue;
                const size_t p = row+x;
                const float z = float(wa*a[2]+wb*b[2]+wc*c[2]);
                if (z <= depth[p]) continue;
                depth[p] = z;
                for (int k = 0; k < 3; ++k)
                    xyz[3*p+k] = float(wa*rest[ia+k]+wb*rest[ib+k]+wc*rest[ic+k]);
            }
        }
    }
}
