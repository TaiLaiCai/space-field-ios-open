#ifndef SPACE_FIELD_GEOMETRY_H
#define SPACE_FIELD_GEOMETRY_H

// North = 0, clockwise. Returns -1 for inputs outside [0, 360].
int sf_octant(double degrees);

typedef struct {
    double x;
    double y;
} SFPoint;

#define SF_COORDINATE_LIMIT_M 10000.0
#define SF_MIN_ERROR_M 0.000001
#define SF_INTERPOINT_MIN_M 0.01
#define SF_MIN_SINE 0.01

#define SF_INTERSECTION_OK 0
#define SF_INTERSECTION_INVALID 1
#define SF_INTERSECTION_SHORT 2
#define SF_INTERSECTION_PARALLEL 3
#define SF_INTERSECTION_COINCIDENT 4
#define SF_INTERSECTION_NEAR_PARALLEL 5
#define SF_INTERSECTION_UNCERTAIN 6

typedef struct {
    int status;
    SFPoint point;
    double maxShift;
} SFIntersection;

// Lines AB and CD are infinite. Inputs, results and optional Euclidean error
// radius per endpoint are in metres. Only OK results have usable coordinates.
SFIntersection sf_intersect(SFPoint a, SFPoint b, SFPoint c, SFPoint d, double radius);

#endif
