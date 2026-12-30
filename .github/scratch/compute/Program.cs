// TEMPORARY, on a scratch branch only: two routines of the translation
// called as compute.f calls them natively, and timed the same way.
using System.Diagnostics;
using System.Globalization;
using Fortrania.Runtime;
using Fortrania.Spice.Toolkit;

unsafe
{
    const int N = 20_000_000;
    const int M = 2_000_000;
    var provider = new DiskFileProvider();
    using var io = new FortranIO(new FortranIOOptions { DefaultProvider = nameof(DiskFileProvider) }, FortranHeap.Native, [provider]);
    using var context = new FortranContext(new FortranContextOptions(), FortranClock.System, FortranHeap.Native, io);
    var spice = context.GetOrCreate<SpiceLib>();

    double x, c0, c1, c2, c3, gm = 398600.4418, dt;
    var pv = stackalloc double[6] { 7000.0, 0.0, 0.0, 0.0, 7.5, 0.0 };
    var pp = stackalloc double[6];

    for (var k = 1; k <= 4; k++)
    {
        var best = double.MaxValue;
        var s = 0.0;
        for (var r = 1; r <= 6; r++)
        {
            s = 0.0;
            var started = Stopwatch.GetTimestamp();
            if (k == 1)
            {
                for (var i = 0; i < N; i++)
                {
                    x = -1.0 + (2.0 * (i % 1000) / 1000.0);
                    spice.STMP03(&x, &c0, &c1, &c2, &c3);
                    s = s + c0 + c1 + c2 + c3;
                }
            }
            else if (k == 2)
            {
                for (var i = 0; i < N; i++)
                {
                    x = 1.5 + ((i % 1000) * 0.01);
                    spice.STMP03(&x, &c0, &c1, &c2, &c3);
                    s = s + c0 + c1 + c2 + c3;
                }
            }
            else if (k == 3)
            {
                for (var i = 0; i < N; i++)
                {
                    x = -1.5 - ((i % 1000) * 0.01);
                    spice.STMP03(&x, &c0, &c1, &c2, &c3);
                    s = s + c0 + c1 + c2 + c3;
                }
            }
            else
            {
                for (var i = 0; i < M; i++)
                {
                    dt = 10.0 + ((i % 1000) * 5.0);
                    spice.PROP2B(&gm, pv, &dt, pp);
                    s = s + pp[0] + pp[4];
                }
            }

            best = Math.Min(best, Stopwatch.GetElapsedTime(started).TotalSeconds);
        }

        Console.WriteLine(string.Create(CultureInfo.InvariantCulture, $"case {k}: {best * 1e9 / (k == 4 ? M : N),10:F2} ns a call, sum {s:E16}"));
    }
}
