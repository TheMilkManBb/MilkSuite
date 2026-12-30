using System;
using System.Windows.Forms;

namespace MilkSuitePhone
{
    static class Program
    {
        [STAThread]
        static int Main(string[] args)
        {
            if (args.Length > 1 && args[0] == "--test") return Tests.Run(args[1]);
            if (args.Length > 2 && args[0] == "--demo") return Tests.Demo(args[1], int.Parse(args[2]));
            if (args.Length > 1 && args[0] == "--shot")
            {
                // A picture of the window (for checking its look), then quit.
                var f = new PhoneForm();
                f.Shown += (s, e) =>
                {
                    var t = new Timer { Interval = 1500 };
                    t.Tick += (s2, e2) => { t.Stop(); using (var b = new System.Drawing.Bitmap(f.Width, f.Height)) { using (var g = System.Drawing.Graphics.FromImage(b)) g.CopyFromScreen(f.Location, System.Drawing.Point.Empty, f.Size); b.Save(args[1]); } f.Close(); };
                    t.Start();
                };
                Application.Run(f);
                return 0;
            }
            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);
            Application.Run(new PhoneForm());
            return 0;
        }
    }
}
