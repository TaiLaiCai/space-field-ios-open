// Exercises the same C implementation as the SwiftUI app. No iOS SDK required.
#include "../App/Geometry/Geometry.h"

#include <math.h>
#include <stdio.h>
#include <stdlib.h>

static unsigned checks, failures;

#define CHECK(expr) do { \
    ++checks; \
    if (!(expr)) { \
        ++failures; \
        fprintf(stderr, "%s:%d failed: %s\n", __FILE__, __LINE__, #expr); \
    } \
} while (0)

static void direction_checks(void) {
    CHECK(sf_octant(0) == 0);
    CHECK(sf_octant(360) == 0);
    CHECK(sf_octant(nextafter(0, -INFINITY)) == -1);
    CHECK(sf_octant(nextafter(360, INFINITY)) == -1);
    CHECK(sf_octant(NAN) == -1);
    CHECK(sf_octant(-INFINITY) == -1);
    CHECK(sf_octant(INFINITY) == -1);

    for (int direction = 0; direction < 8; ++direction) {
        double end = direction * 45.0 + 22.5;
        CHECK(sf_octant(direction * 45.0) == direction);
        CHECK(sf_octant(nextafter(end, -INFINITY)) == direction);
        CHECK(sf_octant(end) == (direction + 1) % 8);
        CHECK(sf_octant(nextafter(end, INFINITY)) == (direction + 1) % 8);
    }
}

static void line_checks(void) {
    const SFPoint a = {0, 0}, b = {4, 0}, c = {1, 2}, d = {1, 4};
    // Infinite lines intersect outside the second segment.
    SFIntersection hit = sf_intersect(a, b, c, d, 0);
    CHECK(hit.status == SF_INTERSECTION_OK);
    CHECK(hit.point.x == 1 && hit.point.y == 0 && hit.maxShift == 0);
    hit = sf_intersect(d, c, b, a, 0.01);
    CHECK(hit.status == SF_INTERSECTION_OK);
    CHECK(hit.point.x == 1 && hit.point.y == 0);
    CHECK(hit.maxShift > 0.04 && hit.maxShift < 0.041);

    const SFPoint low = {-10000, -10000}, high = {10000, 10000};
    hit = sf_intersect(low, high, (SFPoint){10000, -10000}, (SFPoint){-10000, 10000}, 0);
    CHECK(hit.status == SF_INTERSECTION_OK);
    CHECK(hit.point.x == 0 && hit.point.y == 0);
    CHECK(sf_intersect(a, (SFPoint){0.01, 0}, c, d, 0).status == SF_INTERSECTION_OK);
    CHECK(sf_intersect((SFPoint){1000, 0}, (SFPoint){1000.01, 0}, c, d, 0).status ==
          SF_INTERSECTION_OK);
    CHECK(sf_intersect(c, d, a, (SFPoint){0.009, 0}, 0).status == SF_INTERSECTION_SHORT);
    CHECK(sf_intersect(a, a, c, d, 0).status == SF_INTERSECTION_SHORT);
    CHECK(sf_intersect(a, b, c, (SFPoint){0, 2}, 0).status == SF_INTERSECTION_PARALLEL);
    CHECK(sf_intersect(high, low, a, (SFPoint){1, 1}, 0).status == SF_INTERSECTION_COINCIDENT);
    CHECK(sf_intersect(a, b, (SFPoint){5, 1e-7}, (SFPoint){3, 1e-7}, 0).status ==
          SF_INTERSECTION_COINCIDENT);
    CHECK(sf_intersect(a, b, c, (SFPoint){3, 2.01}, 0).status == SF_INTERSECTION_NEAR_PARALLEL);
    CHECK(sf_intersect(a, b, c, (SFPoint){-1, 2.01}, 0).status == SF_INTERSECTION_NEAR_PARALLEL);
    CHECK(sf_intersect(a, b, c, (SFPoint){3, 2.03}, 0).status == SF_INTERSECTION_OK);
    CHECK(sf_intersect(a, b, c, (SFPoint){3, 2.03}, 0.01).status == SF_INTERSECTION_UNCERTAIN);
    CHECK(sf_intersect(a, b, c, d, 1).status == SF_INTERSECTION_UNCERTAIN);
    CHECK(sf_intersect(a, b, c, d, 0.99).status == SF_INTERSECTION_UNCERTAIN);
    CHECK(sf_intersect(a, b, c, d, 1e-6).status == SF_INTERSECTION_OK);

    const double invalid[] = {NAN, INFINITY, -INFINITY, 10000.1, -10000.1};
    for (size_t i = 0; i < sizeof invalid / sizeof invalid[0]; ++i) {
        hit = sf_intersect(a, b, c, (SFPoint){1, invalid[i]}, 0);
        CHECK(hit.status == SF_INTERSECTION_INVALID);
        CHECK(isnan(hit.point.x) && isnan(hit.point.y) && isnan(hit.maxShift));
        CHECK(sf_intersect(a, b, c, d, invalid[i]).status == SF_INTERSECTION_INVALID);
    }
    CHECK(sf_intersect(a, b, c, d, -0.01).status == SF_INTERSECTION_INVALID);
    CHECK(sf_intersect(a, b, c, d, 1e-7).status == SF_INTERSECTION_INVALID);
}

static void uncertainty_checks(void) {
    const SFPoint base[] = {{-2, -2}, {1, 0}, {4, 3}, {2, 4}};
    const double error = 0.1;
    const SFIntersection estimate = sf_intersect(base[0], base[1], base[2], base[3], error);
    CHECK(estimate.status == SF_INTERSECTION_OK);
    // Move each point independently to the N/E/S/W edge of its error disk.
    const SFPoint delta[] = {{0, error}, {error, 0}, {0, -error}, {-error, 0}};
    for (int code = 0; code < 256; ++code) {
        SFPoint p[4];
        for (int i = 0; i < 4; ++i) {
            SFPoint shift = delta[(code >> (2 * i)) & 3];
            p[i] = (SFPoint){base[i].x + shift.x, base[i].y + shift.y};
        }
        SFIntersection hit = sf_intersect(p[0], p[1], p[2], p[3], 0);
        CHECK(hit.status == SF_INTERSECTION_OK &&
              hypot(hit.point.x - estimate.point.x, hit.point.y - estimate.point.y) <=
              estimate.maxShift);
    }
}

int main(void) {
    direction_checks();
    unsigned directions = checks;
    line_checks();
    unsigned lines = checks - directions;
    uncertainty_checks();
    printf("AC-03: %u direction assertions\n", directions);
    printf("AC-06: %u line + %u uncertainty assertions\n", lines, checks - directions - lines);
    printf("C geometry: %u executed, %u passed, %u failed, 0 skipped\n",
           checks, checks - failures, failures);
    return failures ? EXIT_FAILURE : EXIT_SUCCESS;
}
