/* Counts the calls a program makes to the C library's functions of
   mathematics, by standing in front of each: loaded before the library,
   it counts and hands the call on, and writes the counts when the program
   ends. */
#define _GNU_SOURCE
#include <dlfcn.h>
#include <stdio.h>
#include <stdlib.h>

#define ONE(name) \
  static unsigned long long count_##name; \
  double name (double x) { static double (*next) (double); if (!next) next = dlsym (RTLD_NEXT, #name); count_##name++; return next (x); }
#define TWO(name) \
  static unsigned long long count_##name; \
  double name (double x, double y) { static double (*next) (double, double); if (!next) next = dlsym (RTLD_NEXT, #name); count_##name++; return next (x, y); }

ONE (sin) ONE (cos) ONE (tan) ONE (asin) ONE (acos) ONE (atan) ONE (exp) ONE (log) ONE (log10)
ONE (sinh) ONE (cosh) ONE (tanh) ONE (sqrt) ONE (cbrt) ONE (asinh) ONE (acosh) ONE (atanh)
TWO (atan2) TWO (pow) TWO (fmod) TWO (hypot)

static unsigned long long count_sincos;
void sincos (double x, double *s, double *c)
{
  static void (*next) (double, double *, double *);
  if (!next) next = dlsym (RTLD_NEXT, "sincos");
  count_sincos++;
  next (x, s, c);
}

#define SAY(name) fprintf (out, "calls %s %llu\n", #name, count_##name);
__attribute__ ((destructor)) static void say (void)
{
  const char *path = getenv ("COUNT_FILE");
  FILE *out = path ? fopen (path, "w") : stderr;
  if (!out) return;
  SAY (sin) SAY (cos) SAY (sincos) SAY (tan) SAY (asin) SAY (acos) SAY (atan) SAY (atan2) SAY (exp) SAY (log) SAY (log10)
  SAY (pow) SAY (sinh) SAY (cosh) SAY (tanh) SAY (sqrt) SAY (cbrt) SAY (asinh) SAY (acosh) SAY (atanh) SAY (fmod) SAY (hypot)
  if (path) fclose (out);
}
