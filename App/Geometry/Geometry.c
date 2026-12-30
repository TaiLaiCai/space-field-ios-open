#include "Geometry.h"

#include <float.h>
#include <math.h>
#include <stdbool.h>

int sf_octant(double degrees) {
    if (!isfinite(degrees) || degrees < 0.0 || degrees > 360.0) {
        return -1;
    }
    // Adding 22.5 before dividing can round a value just below a boundary up.
    for (int i = 0; i < 8; i++) {
        if (degrees < 22.5 + i * 45.0) {
            return i;
        }
    }
    return 0;
}

static bool valid_point(SFPoint point) {
    return fabs(point.x) <= SF_COORDINATE_LIMIT_M && fabs(point.y) <= SF_COORDINATE_LIMIT_M;
}

static SFPoint subtract(SFPoint a, SFPoint b) {
    return (SFPoint){a.x - b.x, a.y - b.y};
}

static double cross(SFPoint a, SFPoint b) {
    return a.x * b.y - a.y * b.x;
}

static SFIntersection failure(int status) {
    return (SFIntersection){status, {NAN, NAN}, NAN};
}

static double weight(double parameter) {
    return fabs(1.0 - parameter) + fabs(parameter);
}

SFIntersection sf_intersect(SFPoint a, SFPoint b, SFPoint c, SFPoint d, double radius) {
    if (!valid_point(a) || !valid_point(b) || !valid_point(c) || !valid_point(d) ||
        !isfinite(radius) || radius < 0 || (radius > 0 && radius < SF_MIN_ERROR_M) ||
        radius > SF_COORDINATE_LIMIT_M) {
        return failure(SF_INTERSECTION_INVALID);
    }

    const SFPoint r = subtract(b, a), s = subtract(d, c), offset = subtract(c, a);
    const double lengthAB = hypot(r.x, r.y), lengthCD = hypot(s.x, s.y);
    // Subtracting large rounded decimal coordinates can put a nominal
    // centimetre just below the limit (e.g. 1000.01 - 1000).
    const double rounding = 4 * DBL_EPSILON * SF_COORDINATE_LIMIT_M;
    if (fmin(lengthAB, lengthCD) + rounding < SF_INTERPOINT_MIN_M) {
        return failure(SF_INTERSECTION_SHORT);
    }

    const double det = cross(r, s);
    const double sine = fmin(1.0, fabs(det) / (lengthAB * lengthCD));
    if (sine <= 1e-10) {
        // Both endpoint pairs must lie on the opposite line within 1 micrometre.
        const bool same = fabs(cross(offset, r)) <= 1e-6 * lengthAB &&
                          fabs(cross(subtract(d, a), r)) <= 1e-6 * lengthAB &&
                          fabs(cross(offset, s)) <= 1e-6 * lengthCD &&
                          fabs(cross(subtract(b, c), s)) <= 1e-6 * lengthCD;
        return failure(same ? SF_INTERSECTION_COINCIDENT : SF_INTERSECTION_PARALLEL);
    }
    if (sine <= SF_MIN_SINE) {
        return failure(SF_INTERSECTION_NEAR_PARALLEL);
    }

    // A direction vector of length L may move by up to 2 * radius. Its
    // possible rotation is bounded by asin(2 * radius / L) when 2r < L.
    if (2 * radius >= fmin(lengthAB, lengthCD)) {
        return failure(SF_INTERSECTION_UNCERTAIN);
    }
    const double angle = asin(sine) - asin(2 * radius / lengthAB) - asin(2 * radius / lengthCD);
    if (angle <= asin(SF_MIN_SINE)) {
        return failure(SF_INTERSECTION_UNCERTAIN);
    }

    const double t = cross(offset, s) / det, u = cross(offset, r) / det;
    const SFPoint point = {a.x + t * r.x, a.y + t * r.y};
    // On the perturbed AB the same t gives a point within radius * weight(t)
    // of the nominal intersection. Add the two normal distance bounds and
    // divide by the smallest possible sine to bound intersection movement.
    const double maxShift = radius * (weight(t) + weight(u)) / sin(angle);
    return (SFIntersection){SF_INTERSECTION_OK, point, maxShift};
}
