//
//  UMMPVendor.h
//  IsiX/Horos port: scanner vendor from Manufacturer (0008,0070), and the check of a time axis.
//
//  The original compared the whole string with one or two spellings per vendor and closed the panel,
//  in the middle of its set-up, for anything else. Plain C, so Tests/test_vendor.c runs anywhere.
//
//  Copyright (c) 2026 Artem Sobolev. BSD 3-Clause licence (see LICENSE).
//

#ifndef UMMPVendor_h
#define UMMPVendor_h

#include <string.h>
#include <strings.h>

typedef enum {
    UMMPVendorOther = 0,    // unknown or missing: generic timing (Acquisition Time, then Trigger Time)
    UMMPVendorOsiriX,
    UMMPVendorSiemens,
    UMMPVendorGE,
    UMMPVendorPhilips,
    UMMPVendorBruker
} UMMPVendor;

static inline int UMMPHasPrefix(const char *s, const char *prefix)
{
    return strncasecmp(s, prefix, strlen(prefix)) == 0;
}

static inline UMMPVendor UMMPVendorFromManufacturer(const char *s)
{
    if (!s) return UMMPVendorOther;
    while (*s == ' ') s++;
    if (UMMPHasPrefix(s, "osirix")) return UMMPVendorOsiriX;
    if (UMMPHasPrefix(s, "siemens")) return UMMPVendorSiemens;
    // "GE MEDICAL SYSTEMS", "GE HEALTHCARE", "GE" — but not "Gendex", "GEMSS" ...
    if (strcasecmp(s, "ge") == 0 || UMMPHasPrefix(s, "ge ") || UMMPHasPrefix(s, "general electric")) return UMMPVendorGE;
    if (UMMPHasPrefix(s, "philips")) return UMMPVendorPhilips;
    if (UMMPHasPrefix(s, "bruker")) return UMMPVendorBruker;
    return UMMPVendorOther;
}

// time[i] = seconds from the first phase to phase i+1: must be > 0 and increase at every step.
static inline int UMMPTimesIncrease(const double *time, int n)
{
    if (!time || n < 1) return 0;
    for (int i = 0; i < n; i++)
        if (!(time[i] > (i ? time[i-1] : 0.0))) return 0;
    return 1;
}

#endif
