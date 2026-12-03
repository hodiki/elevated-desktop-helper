using System;
using System.Drawing;
using System.IO;
using System.Security.Principal;
using System.Windows.Forms;

internal static class TestMediumWindow
{
    private const string Title = "ELEVATED-HELPER-MEDIUM-TEST";

    [STAThread]
    private static void Main()
    {
        Application.EnableVisualStyles();
        Application.SetCompatibleTextRenderingDefault(false);

        string dir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "elevated-desktop-helper", "medium");
        Directory.CreateDirectory(dir);
        string report = Path.Combine(dir, "test-window.txt");
        File.WriteAllText(report, FormatLine("start", ""));

        var box = new TextBox();
        box.Multiline = true;
        box.Dock = DockStyle.Fill;
        box.Font = new Font("Segoe UI", 12);
        box.TextChanged += delegate
        {
            File.WriteAllText(report, FormatLine("text", box.Text));
        };

        var form = new Form();
        form.Text = Title;
        form.StartPosition = FormStartPosition.CenterScreen;
        form.Width = 520;
        form.Height = 240;
        form.Controls.Add(box);
        form.FormClosed += delegate
        {
            File.WriteAllText(report, FormatLine("closed", box.Text));
        };
        Application.Run(form);
    }

    private static string FormatLine(string state, string text)
    {
        string il = Integrity();
        return DateTime.Now.ToString("o")
            + "\nstate=" + state
            + "\npid=" + System.Diagnostics.Process.GetCurrentProcess().Id
            + "\nintegrity=" + il
            + "\ntext=" + (text ?? "")
            + "\n";
    }

    private static string Integrity()
    {
        var id = WindowsIdentity.GetCurrent();
        foreach (var g in id.Groups)
        {
            switch (g.Value)
            {
                case "S-1-16-4096": return "Low";
                case "S-1-16-8192": return "Medium";
                case "S-1-16-8448": return "MediumPlus";
                case "S-1-16-12288": return "High";
                case "S-1-16-16384": return "System";
            }
        }
        return "unknown";
    }
}
