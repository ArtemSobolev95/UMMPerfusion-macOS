// Checks of Sources/UMMPVendor.h (vendor recognition, time axis check).
//   cc -O2 -o /tmp/test_vendor Tests/test_vendor.c -lm && /tmp/test_vendor
#include <stdio.h>
#include <math.h>
#include "../Sources/UMMPVendor.h"

static int failed = 0;
static void vendor(const char *s, UMMPVendor want)
{
    UMMPVendor got = UMMPVendorFromManufacturer(s);
    if (got != want) { printf("FAILED: \"%s\" -> %d, expected %d\n", s ? s : "(none)", got, want); failed++; }
}
static void axis(const double *t, int n, int want, const char *what)
{
    if (UMMPTimesIncrease(t, n) != want) { printf("FAILED: %s\n", what); failed++; }
}

int main(void)
{
    // spellings the plugin accepted before
    vendor("OsiriX", UMMPVendorOsiriX);
    vendor("SIEMENS", UMMPVendorSiemens);
    vendor("Siemens Healthineers", UMMPVendorSiemens);
    vendor("GE MEDICAL SYSTEMS", UMMPVendorGE);
    vendor("Philips Medical Systems", UMMPVendorPhilips);
    vendor("Bruker BioSpin MRI GmbH", UMMPVendorBruker);
    // other spellings
    vendor("Siemens", UMMPVendorSiemens);
    vendor("GE HEALTHCARE", UMMPVendorGE);
    vendor("GE HealthCare", UMMPVendorGE);
    vendor("GE", UMMPVendorGE);
    vendor("Philips", UMMPVendorPhilips);
    vendor("Philips Healthcare", UMMPVendorPhilips);
    // anything else: generic timing
    vendor(NULL, UMMPVendorOther);
    vendor("", UMMPVendorOther);
    vendor("TOSHIBA", UMMPVendorOther);
    vendor("CANON_MEC", UMMPVendorOther);
    vendor("UIH", UMMPVendorOther);
    vendor("Hitachi Medical Corporation", UMMPVendorOther);
    vendor("Gendex", UMMPVendorOther);

    double good[] = {1.5, 3.0, 4.5}, zero[] = {0, 0, 0}, gap[] = {1.5, 1.5, 3.0}, bad[] = {1.5, NAN, 4.5};
    axis(good, 3, 1, "regular axis");
    axis(zero, 3, 0, "zeros");
    axis(gap, 3, 0, "repeated time");
    axis(bad, 3, 0, "NaN");
    axis(good, 0, 0, "no intervals");

    if (!failed) printf("all checks passed\n");
    return failed ? 1 : 0;
}
