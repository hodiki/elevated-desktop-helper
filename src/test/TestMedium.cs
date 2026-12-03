using System;
using System.Drawing;
using System.IO;
using System.Security.Principal;
using System.Windows.Forms;

internal static class TestMedium
{
    private const string Title = "ELEVATED-HELPER-MED-TEST";

    [STAThread]
    private static void Main()
    {
        Application.EnableVisualStyles();
        Application.SetCompatibleTextRenderingDefault(false);

        string dir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "elevated-desktop-helper", "medium");
        Directory.CreateDirectory(dir);
        string report = Path.Combine(dir, "test-medium.txt");
        var id = WindowsIdentity.GetCurrent();
        var prin = new WindowsPrincipal(id);
        string il = Integrity(id);
        bool admin = prin.IsInRole(WindowsBuiltInRole.Administrator);
        File.WriteAllText(report,
            DateTime.Now.ToString("o")
            + "\nstate=start"
            + "\npid=" + System.Diagnostics.Process.GetCurrentProcess().Id
            + "\nintegrity=" + il
            + "\nisAdmin=" + admin
            + "\n");

        var label = new Label();
        label.Dock = DockStyle.Fill;
        label.TextAlign = ContentAlignment.MiddleCenter;
        label.Font = new Font("Segoe UI", 12);
        label.Text = "Medium test\r\nintegrity=" + il + "\r\nadmin=" + admin + "\r\npid=" + System.Diagnostics.Process.GetCurrentProcess().Id;

        var form = new Form();
        form.Text = Title;
        form.StartPosition = FormStartPosition.CenterScreen;
        form.Width = 420;
        form.Height = 200;
        form.Controls.Add(label);
        Application.Run(form);
    }

    private static string Integrity(WindowsIdentity id)
    {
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
