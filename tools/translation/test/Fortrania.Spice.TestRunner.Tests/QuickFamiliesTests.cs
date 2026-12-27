using Shouldly;

namespace Fortrania.Spice.TestRunner.Tests;

/// <summary>
/// The quick set of the toolkit's own test families, translated, run as a
/// test: every family but those listed as slow, each in an instance of its
/// own with its files in memory, as the runner runs them. It is the widest
/// check there is of what the translation does, and takes the place of the
/// unit tests a translated library has none of.
/// </summary>
/// <remarks>
/// A pipeline runs it for every change. On a developer's machine it is
/// skipped unless asked for, since it takes minutes there where the other
/// tests take seconds: set <c>SPICE_TEST_FAMILIES</c> to anything, or run
/// the runner itself, which takes chosen families too. Every family, the
/// slow ones among them, and the other places procedures may keep their
/// local buffers in are run on the host where asked for, by the workflow
/// that is started by hand.
/// </remarks>
public sealed class QuickFamiliesTests
{
    private const string Asked = "SPICE_TEST_FAMILIES";

    [Fact]
    public void Run_WhenTheQuickFamiliesAreRun_ShouldPassEveryOne()
    {
        // Arrange: what the runner prints is kept, to be shown where a
        // family fails.
        Assert.SkipUnless(
            Environment.GetEnvironmentVariable("GITHUB_ACTIONS") == "true" || !string.IsNullOrEmpty(Environment.GetEnvironmentVariable(Asked)),
            $"The test families are run by the pipelines; here, set {Asked} to run them.");
        var options = RunnerOptions.Parse(["--quick"]).ShouldNotBeNull();
        var before = Console.Out;
        using var printed = new StringWriter();
        Console.SetOut(printed);

        // Act
        int ended;
        try
        {
            ended = Runner.Run(options);
        }
        finally
        {
            Console.SetOut(before);
        }

        // Assert
        ended.ShouldBe(0, printed.ToString());
    }
}
