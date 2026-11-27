// Motyw launchera: ciemny, plaski panel z wlasnym paskiem tytulu.
// Tekstura skina Flash (Theme/background.png) jest osadzona w exe i sluzy
// za delikatne tlo; cala reszta rysowana jest wektorowo, zeby uklad ladnie
// wchodzil przy 125% i 150% DPI.
// Kompatybilne z kompilatorem C# 5 z .NET Framework 4.x.
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.IO;
using System.Runtime.InteropServices;
using System.Windows.Forms;

namespace OtcLauncher
{
    // Ikony rysowane linia - nie ma plikow do dolozenia, a kazdy rozmiar jest ostry.
    enum Glyph
    {
        None, Download, News, Gear, Sliders, Bolt, Clock, Package, Check, Play, Close,
        Minimize, Chevron, Globe, User, Chat, Folder, Refresh, Dot, Warning, Cancel
    }

    static class FlashTheme
    {
        // --- paleta (ciemna zielen klienta + zloto Flash) ---
        public static readonly Color ShellColor = Color.FromArgb(15, 22, 25);
        public static readonly Color SidebarColor = Color.FromArgb(11, 17, 19);
        public static readonly Color TitleColor = Color.FromArgb(10, 15, 17);
        public static readonly Color BackgroundColor = Color.FromArgb(15, 22, 25);
        public static readonly Color CardColor = Color.FromArgb(24, 34, 38);
        public static readonly Color CardHiColor = Color.FromArgb(31, 44, 49);
        public static readonly Color PanelColor = Color.FromArgb(20, 29, 32);
        public static readonly Color BorderColor = Color.FromArgb(40, 56, 61);
        public static readonly Color TextColor = Color.FromArgb(227, 232, 226);
        public static readonly Color MutedColor = Color.FromArgb(133, 152, 152);
        public static readonly Color FaintColor = Color.FromArgb(94, 112, 113);
        public static readonly Color GoldColor = Color.FromArgb(235, 178, 69);
        public static readonly Color GoldDeepColor = Color.FromArgb(190, 128, 32);
        public static readonly Color GreenColor = Color.FromArgb(96, 198, 126);
        public static readonly Color RedColor = Color.FromArgb(222, 108, 88);

        static readonly Dictionary<string, Image> Images = new Dictionary<string, Image>();

        public static Image Asset(string name)
        {
            lock (Images)
            {
                Image result;
                if (Images.TryGetValue(name, out result)) return result;
                string resource = "OtcLauncher.Flash." + name + ".png";
                using (Stream stream = typeof(FlashTheme).Assembly.GetManifestResourceStream(resource))
                {
                    if (stream == null)
                        throw new InvalidOperationException("Brak osadzonego zasobu Flash: " + resource +
                            ". Skompiluj launcher przez build-launcher.ps1.");
                    using (Image original = Image.FromStream(stream)) result = new Bitmap(original);
                }
                Images.Add(name, result);
                return result;
            }
        }

        // Jedyny czujnik DPI w tym pliku - testy podmieniaja to wyrazenie.
        public static float Scale(Graphics graphics)
        {
            return Math.Max(1f, graphics.DpiX / 96f);
        }

        public static int Px(float value, float scale)
        {
            return Math.Max(1, (int)Math.Round(value * scale));
        }

        public static void Tile(Graphics graphics, Rectangle bounds, string name)
        {
            if (bounds.Width < 1 || bounds.Height < 1) return;
            using (TextureBrush texture = new TextureBrush(Asset(name), WrapMode.Tile))
            using (Matrix transform = new Matrix(Scale(graphics), 0, 0, Scale(graphics), bounds.X, bounds.Y))
            {
                texture.Transform = transform;
                graphics.FillRectangle(texture, bounds);
            }
        }

        // Tlo okna: tekstura klienta przygaszona tak, zeby zostal z niej tylko szum.
        public static void Shell(Graphics graphics, Rectangle bounds, Rectangle window)
        {
            if (bounds.Width < 1 || bounds.Height < 1) return;
            using (SolidBrush fill = new SolidBrush(ShellColor)) graphics.FillRectangle(fill, bounds);
            GraphicsState saved = graphics.Save();
            try
            {
                graphics.SetClip(bounds, CombineMode.Intersect);
                Tile(graphics, window, "background");
                using (SolidBrush veil = new SolidBrush(Color.FromArgb(226, ShellColor)))
                    graphics.FillRectangle(veil, window);
                // Delikatna poswiata u gory - inaczej plaskie tlo wyglada martwo.
                int glow = Math.Max(1, window.Height / 2);
                using (LinearGradientBrush light = new LinearGradientBrush(
                    new Rectangle(window.X, window.Y, Math.Max(1, window.Width), glow),
                    Color.FromArgb(26, 90, 150, 140), Color.FromArgb(0, 0, 0, 0), LinearGradientMode.Vertical))
                    graphics.FillRectangle(light, window.X, window.Y, window.Width, glow);
            }
            finally { graphics.Restore(saved); }
        }

        // Nieprzezroczyste tlo pod kontrolka. Proszenie WinForms o przerysowanie
        // rodzica potrafi wdrukowac w bufor piksele sasiadow (blad z wersji 1.2),
        // wiec kazde odmalowanie samo klada caly swoj kawalek tla.
        public static void ControlBackground(Graphics graphics, Control control)
        {
            int dx = control.Left, dy = control.Top;
            Control parent = control.Parent;
            while (parent is ShellPanel)
            {
                dx += parent.Left;
                dy += parent.Top;
                parent = parent.Parent;
            }
            FlashForm form = parent as FlashForm;
            if (form != null)
            {
                Shell(graphics, control.ClientRectangle,
                      new Rectangle(-dx, -dy, form.ClientSize.Width, form.ClientSize.Height));
                return;
            }
            Color color = parent == null ? ShellColor : parent.BackColor;
            if (color.A < 255) color = ShellColor;
            using (SolidBrush brush = new SolidBrush(color))
                graphics.FillRectangle(brush, control.ClientRectangle);
        }

        public static GraphicsPath Round(Rectangle bounds, int radius)
        {
            GraphicsPath path = new GraphicsPath();
            int d = Math.Max(0, Math.Min(radius * 2, Math.Min(bounds.Width, bounds.Height)));
            if (d <= 1)
            {
                path.AddRectangle(bounds);
                return path;
            }
            path.AddArc(bounds.Left, bounds.Top, d, d, 180, 90);
            path.AddArc(bounds.Right - d - 1, bounds.Top, d, d, 270, 90);
            path.AddArc(bounds.Right - d - 1, bounds.Bottom - d - 1, d, d, 0, 90);
            path.AddArc(bounds.Left, bounds.Bottom - d - 1, d, d, 90, 90);
            path.CloseFigure();
            return path;
        }

        public static void Fill(Graphics graphics, Rectangle bounds, int radius, Color color)
        {
            if (bounds.Width < 1 || bounds.Height < 1) return;
            SmoothingMode mode = graphics.SmoothingMode;
            graphics.SmoothingMode = SmoothingMode.AntiAlias;
            using (GraphicsPath path = Round(bounds, radius))
            using (SolidBrush brush = new SolidBrush(color))
                graphics.FillPath(brush, path);
            graphics.SmoothingMode = mode;
        }

        public static void Outline(Graphics graphics, Rectangle bounds, int radius, Color color, float width)
        {
            if (bounds.Width < 2 || bounds.Height < 2) return;
            SmoothingMode mode = graphics.SmoothingMode;
            graphics.SmoothingMode = SmoothingMode.AntiAlias;
            using (GraphicsPath path = Round(new Rectangle(bounds.X, bounds.Y, bounds.Width - 1, bounds.Height - 1), radius))
            using (Pen pen = new Pen(color, width))
                graphics.DrawPath(pen, path);
            graphics.SmoothingMode = mode;
        }

        // Kafelek: jednolite wypelnienie i obrys. Bez gradientu - kontrolki w srodku
        // kalda pod soba plaski kolor karty i kazdy cien bylby widoczny jako ramka.
        public static void Card(Graphics graphics, Rectangle bounds, float scale, Color fill, Color border)
        {
            int radius = Px(6, scale);
            Fill(graphics, bounds, radius, fill);
            Outline(graphics, bounds, radius, border, 1f);
        }

        public static void Hairline(Graphics graphics, int x, int y, int width, Color color)
        {
            if (width < 1) return;
            using (SolidBrush brush = new SolidBrush(color))
                graphics.FillRectangle(brush, x, y, width, 1);
        }

        // Pasek postepu: tor, wypelnienie z gradientem i blyszczaca krawedz.
        public static void Progress(Graphics graphics, Rectangle bounds, double value, float scale,
                                    Color from, Color to)
        {
            if (bounds.Width < 2 || bounds.Height < 2) return;
            int radius = bounds.Height / 2;
            Fill(graphics, bounds, radius, Color.FromArgb(10, 16, 18));
            Outline(graphics, bounds, radius, Color.FromArgb(52, 70, 75), 1f);
            value = Double.IsNaN(value) ? 0 : Math.Max(0, Math.Min(1, value));
            int width = (int)Math.Round((bounds.Width - 2) * value);
            if (width < 2) return;
            Rectangle fill = new Rectangle(bounds.X + 1, bounds.Y + 1, width, Math.Max(1, bounds.Height - 2));
            SmoothingMode mode = graphics.SmoothingMode;
            graphics.SmoothingMode = SmoothingMode.AntiAlias;
            using (GraphicsPath path = Round(fill, Math.Max(1, radius - 1)))
            using (LinearGradientBrush brush = new LinearGradientBrush(
                new Rectangle(fill.X, fill.Y, Math.Max(1, fill.Width), Math.Max(1, fill.Height)),
                from, to, LinearGradientMode.Horizontal))
                graphics.FillPath(brush, path);
            if (fill.Height >= 6)
                using (GraphicsPath path = Round(new Rectangle(fill.X + 1, fill.Y + 1,
                        Math.Max(1, fill.Width - 2), Math.Max(1, fill.Height / 3)), Math.Max(1, radius - 1)))
                using (SolidBrush shine = new SolidBrush(Color.FromArgb(60, 255, 255, 255)))
                    graphics.FillPath(shine, path);
            graphics.SmoothingMode = mode;
        }

        public static TextFormatFlags TextFlags(Control control)
        {
            TextFormatFlags flags = TextFormatFlags.VerticalCenter | TextFormatFlags.SingleLine |
                                    TextFormatFlags.EndEllipsis | TextFormatFlags.PreserveGraphicsClipping;
            if (control.RightToLeft == RightToLeft.Yes) flags |= TextFormatFlags.RightToLeft;
            return flags;
        }

        public static void Text(Graphics graphics, string text, Font font, Rectangle bounds, Color color,
                                TextFormatFlags flags)
        {
            if (string.IsNullOrEmpty(text) || bounds.Width < 1 || bounds.Height < 1) return;
            TextRenderer.DrawText(graphics, text, font, bounds, color, flags | TextFormatFlags.NoPrefix);
        }

        public static void Left(Graphics graphics, string text, Font font, Rectangle bounds, Color color)
        {
            Text(graphics, text, font, bounds, color,
                 TextFormatFlags.Left | TextFormatFlags.VerticalCenter | TextFormatFlags.SingleLine |
                 TextFormatFlags.EndEllipsis);
        }

        public static void Right(Graphics graphics, string text, Font font, Rectangle bounds, Color color)
        {
            Text(graphics, text, font, bounds, color,
                 TextFormatFlags.Right | TextFormatFlags.VerticalCenter | TextFormatFlags.SingleLine |
                 TextFormatFlags.EndEllipsis);
        }

        public static void Center(Graphics graphics, string text, Font font, Rectangle bounds, Color color)
        {
            Text(graphics, text, font, bounds, color,
                 TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter | TextFormatFlags.SingleLine |
                 TextFormatFlags.EndEllipsis);
        }

        // Rozstrzelone wersaliki dla malych podpisow (SPEED, TIME LEFT...).
        public static int Spaced(Graphics graphics, string text, Font font, int x, Rectangle line, Color color,
                                 float spacing)
        {
            if (string.IsNullOrEmpty(text)) return x;
            TextFormatFlags flags = TextFormatFlags.NoPadding | TextFormatFlags.VerticalCenter |
                                    TextFormatFlags.SingleLine | TextFormatFlags.NoPrefix;
            foreach (char c in text)
            {
                string s = c.ToString();
                Size size = TextRenderer.MeasureText(graphics, s, font, new Size(int.MaxValue, int.MaxValue), flags);
                TextRenderer.DrawText(graphics, s, font, new Rectangle(x, line.Y, size.Width + 2, line.Height),
                                      color, flags);
                x += size.Width + (int)Math.Round(spacing);
            }
            return x;
        }

        public static int SpacedWidth(Graphics graphics, string text, Font font, float spacing)
        {
            if (string.IsNullOrEmpty(text)) return 0;
            TextFormatFlags flags = TextFormatFlags.NoPadding | TextFormatFlags.NoPrefix;
            int width = 0;
            foreach (char c in text)
                width += TextRenderer.MeasureText(graphics, c.ToString(), font,
                    new Size(int.MaxValue, int.MaxValue), flags).Width + (int)Math.Round(spacing);
            return width;
        }

        // ------------------------------------------------------------------
        // Ikony
        // ------------------------------------------------------------------
        public static void Icon(Graphics graphics, Glyph glyph, Rectangle box, Color color, float scale)
        {
            if (glyph == Glyph.None || box.Width < 4 || box.Height < 4) return;
            int side = Math.Min(box.Width, box.Height);
            RectangleF r = new RectangleF(box.X + (box.Width - side) / 2f, box.Y + (box.Height - side) / 2f, side, side);
            GraphicsState saved = graphics.Save();
            try
            {
                graphics.SmoothingMode = SmoothingMode.AntiAlias;
                float w = Math.Max(1.2f, side / 11f);
                using (Pen pen = new Pen(color, w))
                using (SolidBrush brush = new SolidBrush(color))
                {
                    pen.StartCap = LineCap.Round;
                    pen.EndCap = LineCap.Round;
                    pen.LineJoin = LineJoin.Round;
                    Draw(graphics, glyph, r, pen, brush);
                }
            }
            finally { graphics.Restore(saved); }
        }

        static void Draw(Graphics g, Glyph glyph, RectangleF r, Pen pen, SolidBrush brush)
        {
            float x = r.X, y = r.Y, s = r.Width;
            switch (glyph)
            {
                case Glyph.Download:
                    g.DrawLine(pen, x + s * .5f, y + s * .14f, x + s * .5f, y + s * .62f);
                    g.DrawLines(pen, new PointF[] {
                        new PointF(x + s * .28f, y + s * .44f), new PointF(x + s * .5f, y + s * .66f),
                        new PointF(x + s * .72f, y + s * .44f) });
                    g.DrawLines(pen, new PointF[] {
                        new PointF(x + s * .18f, y + s * .74f), new PointF(x + s * .18f, y + s * .86f),
                        new PointF(x + s * .82f, y + s * .86f), new PointF(x + s * .82f, y + s * .74f) });
                    break;
                case Glyph.News:
                    g.DrawRectangle(pen, x + s * .16f, y + s * .2f, s * .68f, s * .6f);
                    g.DrawLine(pen, x + s * .28f, y + s * .38f, x + s * .72f, y + s * .38f);
                    g.DrawLine(pen, x + s * .28f, y + s * .52f, x + s * .72f, y + s * .52f);
                    g.DrawLine(pen, x + s * .28f, y + s * .66f, x + s * .56f, y + s * .66f);
                    break;
                case Glyph.Gear:
                    g.DrawEllipse(pen, x + s * .34f, y + s * .34f, s * .32f, s * .32f);
                    for (int i = 0; i < 8; i++)
                    {
                        double a = i * Math.PI / 4;
                        float cx = x + s * .5f, cy = y + s * .5f;
                        g.DrawLine(pen,
                            cx + (float)Math.Cos(a) * s * .26f, cy + (float)Math.Sin(a) * s * .26f,
                            cx + (float)Math.Cos(a) * s * .42f, cy + (float)Math.Sin(a) * s * .42f);
                    }
                    break;
                case Glyph.Sliders:
                    g.DrawLine(pen, x + s * .16f, y + s * .34f, x + s * .84f, y + s * .34f);
                    g.DrawLine(pen, x + s * .16f, y + s * .66f, x + s * .84f, y + s * .66f);
                    g.FillEllipse(brush, x + s * .56f, y + s * .24f, s * .2f, s * .2f);
                    g.FillEllipse(brush, x + s * .24f, y + s * .56f, s * .2f, s * .2f);
                    break;
                case Glyph.Bolt:
                    g.FillPolygon(brush, new PointF[] {
                        new PointF(x + s * .56f, y + s * .1f), new PointF(x + s * .26f, y + s * .56f),
                        new PointF(x + s * .46f, y + s * .56f), new PointF(x + s * .42f, y + s * .9f),
                        new PointF(x + s * .74f, y + s * .42f), new PointF(x + s * .52f, y + s * .42f) });
                    break;
                case Glyph.Clock:
                    g.DrawEllipse(pen, x + s * .14f, y + s * .14f, s * .72f, s * .72f);
                    g.DrawLine(pen, x + s * .5f, y + s * .3f, x + s * .5f, y + s * .52f);
                    g.DrawLine(pen, x + s * .5f, y + s * .52f, x + s * .68f, y + s * .62f);
                    break;
                case Glyph.Package:
                    g.DrawLines(pen, new PointF[] {
                        new PointF(x + s * .5f, y + s * .14f), new PointF(x + s * .86f, y + s * .32f),
                        new PointF(x + s * .86f, y + s * .68f), new PointF(x + s * .5f, y + s * .86f),
                        new PointF(x + s * .14f, y + s * .68f), new PointF(x + s * .14f, y + s * .32f),
                        new PointF(x + s * .5f, y + s * .14f) });
                    g.DrawLine(pen, x + s * .14f, y + s * .32f, x + s * .5f, y + s * .5f);
                    g.DrawLine(pen, x + s * .86f, y + s * .32f, x + s * .5f, y + s * .5f);
                    g.DrawLine(pen, x + s * .5f, y + s * .5f, x + s * .5f, y + s * .86f);
                    break;
                case Glyph.Check:
                    g.DrawLines(pen, new PointF[] {
                        new PointF(x + s * .2f, y + s * .52f), new PointF(x + s * .42f, y + s * .74f),
                        new PointF(x + s * .8f, y + s * .26f) });
                    break;
                case Glyph.Play:
                    g.FillPolygon(brush, new PointF[] {
                        new PointF(x + s * .26f, y + s * .16f), new PointF(x + s * .84f, y + s * .5f),
                        new PointF(x + s * .26f, y + s * .84f) });
                    break;
                case Glyph.Close:
                    g.DrawLine(pen, x + s * .26f, y + s * .26f, x + s * .74f, y + s * .74f);
                    g.DrawLine(pen, x + s * .74f, y + s * .26f, x + s * .26f, y + s * .74f);
                    break;
                case Glyph.Minimize:
                    g.DrawLine(pen, x + s * .24f, y + s * .52f, x + s * .76f, y + s * .52f);
                    break;
                case Glyph.Chevron:
                    g.DrawLines(pen, new PointF[] {
                        new PointF(x + s * .28f, y + s * .42f), new PointF(x + s * .5f, y + s * .62f),
                        new PointF(x + s * .72f, y + s * .42f) });
                    break;
                case Glyph.Globe:
                    g.DrawEllipse(pen, x + s * .14f, y + s * .14f, s * .72f, s * .72f);
                    g.DrawEllipse(pen, x + s * .36f, y + s * .14f, s * .28f, s * .72f);
                    g.DrawLine(pen, x + s * .16f, y + s * .5f, x + s * .84f, y + s * .5f);
                    break;
                case Glyph.User:
                    g.DrawEllipse(pen, x + s * .34f, y + s * .18f, s * .32f, s * .32f);
                    g.DrawArc(pen, x + s * .18f, y + s * .56f, s * .64f, s * .58f, 200, 140);
                    break;
                case Glyph.Chat:
                    g.DrawLines(pen, new PointF[] {
                        new PointF(x + s * .2f, y + s * .7f), new PointF(x + s * .16f, y + s * .3f),
                        new PointF(x + s * .84f, y + s * .3f), new PointF(x + s * .84f, y + s * .7f),
                        new PointF(x + s * .42f, y + s * .7f), new PointF(x + s * .28f, y + s * .86f),
                        new PointF(x + s * .28f, y + s * .7f), new PointF(x + s * .2f, y + s * .7f) });
                    break;
                case Glyph.Folder:
                    g.DrawLines(pen, new PointF[] {
                        new PointF(x + s * .14f, y + s * .78f), new PointF(x + s * .14f, y + s * .24f),
                        new PointF(x + s * .44f, y + s * .24f), new PointF(x + s * .54f, y + s * .38f),
                        new PointF(x + s * .86f, y + s * .38f), new PointF(x + s * .86f, y + s * .78f),
                        new PointF(x + s * .14f, y + s * .78f) });
                    break;
                case Glyph.Refresh:
                    g.DrawArc(pen, x + s * .18f, y + s * .18f, s * .64f, s * .64f, 40, 280);
                    g.DrawLines(pen, new PointF[] {
                        new PointF(x + s * .58f, y + s * .12f), new PointF(x + s * .86f, y + s * .26f),
                        new PointF(x + s * .62f, y + s * .44f) });
                    break;
                case Glyph.Dot:
                    g.FillEllipse(brush, x + s * .34f, y + s * .34f, s * .32f, s * .32f);
                    break;
                case Glyph.Warning:
                    g.DrawLines(pen, new PointF[] {
                        new PointF(x + s * .5f, y + s * .14f), new PointF(x + s * .9f, y + s * .84f),
                        new PointF(x + s * .1f, y + s * .84f), new PointF(x + s * .5f, y + s * .14f) });
                    g.DrawLine(pen, x + s * .5f, y + s * .42f, x + s * .5f, y + s * .62f);
                    g.FillEllipse(brush, x + s * .44f, y + s * .68f, s * .12f, s * .12f);
                    break;
                case Glyph.Cancel:
                    g.DrawEllipse(pen, x + s * .14f, y + s * .14f, s * .72f, s * .72f);
                    g.DrawLine(pen, x + s * .34f, y + s * .34f, x + s * .66f, y + s * .66f);
                    g.DrawLine(pen, x + s * .66f, y + s * .34f, x + s * .34f, y + s * .66f);
                    break;
            }
        }
    }

    // ======================================================================
    // Okno bez ramki systemowej
    // ======================================================================
    class FlashForm : Form
    {
        public FlashForm()
        {
            SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer |
                     ControlStyles.ResizeRedraw, true);
            FormBorderStyle = FormBorderStyle.None;
            BackColor = FlashTheme.ShellColor;
            ForeColor = FlashTheme.TextColor;
            KeyPreview = true;
        }

        protected override CreateParams CreateParams
        {
            get
            {
                CreateParams cp = base.CreateParams;
                try { cp.ClassStyle |= 0x00020000; }   // CS_DROPSHADOW - cien pod oknem bez ramki
                catch { }
                return cp;
            }
        }

        protected override void OnPaintBackground(PaintEventArgs e)
        {
            FlashTheme.Shell(e.Graphics, e.ClipRectangle, ClientRectangle);
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            base.OnPaint(e);
            Rectangle bounds = ClientRectangle;
            using (Pen pen = new Pen(Color.FromArgb(54, 74, 78)))
                e.Graphics.DrawRectangle(pen, 0, 0, bounds.Width - 1, bounds.Height - 1);
        }
    }

    // Przeciaganie okna za dowolny obszar (pasek tytulu). Na Windows oddajemy
    // to systemowi - dzieki temu dziala przyciaganie do krawedzi; pod mono
    // (podglady na VPS) zostaje wariant reczny.
    static class WindowDrag
    {
        [DllImport("user32.dll")] static extern bool ReleaseCapture();
        [DllImport("user32.dll")] static extern IntPtr SendMessage(IntPtr hWnd, int msg, IntPtr wParam, IntPtr lParam);

        static bool _nativeBroken;

        public static bool Begin(Form form)
        {
            if (form == null || _nativeBroken || !form.IsHandleCreated) return false;
            try
            {
                ReleaseCapture();
                SendMessage(form.Handle, 0xA1 /* WM_NCLBUTTONDOWN */, (IntPtr)2 /* HTCAPTION */, IntPtr.Zero);
                return true;
            }
            catch { _nativeBroken = true; return false; }
        }
    }

    // ======================================================================
    // Pasek tytulu: ikona, nazwa serwera i przyciski okna
    // ======================================================================
    class TitleBar : Control
    {
        Form _form;
        Point _grab;
        bool _dragging;

        public string Caption = "";
        public string Subtitle = "";
        public Font CaptionFont;
        public Font SubtitleFont;

        public TitleBar()
        {
            SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint |
                     ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw |
                     ControlStyles.Opaque, true);
            BackColor = FlashTheme.TitleColor;
        }

        protected override void OnHandleCreated(EventArgs e)
        {
            base.OnHandleCreated(e);
            _form = FindForm();
        }

        protected override void OnMouseDown(MouseEventArgs e)
        {
            base.OnMouseDown(e);
            if (e.Button != MouseButtons.Left) return;
            if (_form == null) _form = FindForm();
            if (_form == null) return;
            if (WindowDrag.Begin(_form)) return;
            _dragging = true;
            _grab = Control.MousePosition;
            Capture = true;
        }

        protected override void OnMouseMove(MouseEventArgs e)
        {
            base.OnMouseMove(e);
            if (!_dragging || _form == null) return;
            Point now = Control.MousePosition;
            _form.Location = new Point(_form.Left + now.X - _grab.X, _form.Top + now.Y - _grab.Y);
            _grab = now;
        }

        protected override void OnMouseUp(MouseEventArgs e)
        {
            _dragging = false;
            Capture = false;
            base.OnMouseUp(e);
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = e.Graphics;
            float scale = FlashTheme.Scale(g);
            Rectangle bounds = ClientRectangle;
            using (SolidBrush back = new SolidBrush(FlashTheme.TitleColor))
                g.FillRectangle(back, bounds);
            using (LinearGradientBrush tint = new LinearGradientBrush(bounds,
                Color.FromArgb(70, 32, 58, 56), Color.FromArgb(0, 0, 0, 0), LinearGradientMode.Horizontal))
                g.FillRectangle(tint, bounds);
            FlashTheme.Hairline(g, bounds.X, bounds.Bottom - 1, bounds.Width, Color.FromArgb(46, 64, 68));

            int pad = FlashTheme.Px(12, scale);
            int mark = FlashTheme.Px(18, scale);
            Rectangle logo = new Rectangle(pad, (bounds.Height - mark) / 2, mark, mark);
            FlashTheme.Fill(g, logo, FlashTheme.Px(4, scale), FlashTheme.GoldColor);
            FlashTheme.Icon(g, Glyph.Play, Rectangle.Inflate(logo, -FlashTheme.Px(4, scale), -FlashTheme.Px(4, scale)),
                            FlashTheme.TitleColor, scale);

            Font caption = CaptionFont != null ? CaptionFont : Font;
            Rectangle line = new Rectangle(0, 0, bounds.Width, bounds.Height);
            int x = logo.Right + FlashTheme.Px(9, scale);
            x = FlashTheme.Spaced(g, Caption, caption, x, line, FlashTheme.TextColor, FlashTheme.Px(1, scale));
            if (!string.IsNullOrEmpty(Subtitle))
            {
                Font subtitle = SubtitleFont != null ? SubtitleFont : Font;
                FlashTheme.Spaced(g, Subtitle, subtitle, x + FlashTheme.Px(8, scale), line,
                                  FlashTheme.FaintColor, FlashTheme.Px(2, scale));
            }
        }
    }

    // Przycisk okna (minimalizacja / zamkniecie).
    class WindowButton : Control
    {
        bool _hover, _pressed;

        public Glyph Kind = Glyph.Close;
        public Color HoverColor = Color.FromArgb(40, 56, 60);

        public WindowButton()
        {
            SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint |
                     ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw |
                     ControlStyles.Opaque, true);
            BackColor = FlashTheme.TitleColor;
            Cursor = Cursors.Hand;
        }

        protected override void OnMouseEnter(EventArgs e) { _hover = true; base.OnMouseEnter(e); Invalidate(); }
        protected override void OnMouseLeave(EventArgs e) { _hover = false; _pressed = false; base.OnMouseLeave(e); Invalidate(); }
        protected override void OnMouseDown(MouseEventArgs e) { _pressed = true; base.OnMouseDown(e); Invalidate(); }
        protected override void OnMouseUp(MouseEventArgs e) { _pressed = false; base.OnMouseUp(e); Invalidate(); }

        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = e.Graphics;
            float scale = FlashTheme.Scale(g);
            using (SolidBrush back = new SolidBrush(FlashTheme.TitleColor))
                g.FillRectangle(back, ClientRectangle);
            using (LinearGradientBrush tint = new LinearGradientBrush(ClientRectangle,
                Color.FromArgb(0, 0, 0, 0), Color.FromArgb(0, 0, 0, 0), LinearGradientMode.Horizontal))
                g.FillRectangle(tint, ClientRectangle);
            if (_hover || _pressed)
                using (SolidBrush hover = new SolidBrush(_pressed ? ControlPaint.Dark(HoverColor, .2f) : HoverColor))
                    g.FillRectangle(hover, ClientRectangle);
            Color color = _hover ? FlashTheme.TextColor : FlashTheme.MutedColor;
            int side = FlashTheme.Px(14, scale);
            FlashTheme.Icon(g, Kind, new Rectangle((Width - side) / 2, (Height - side) / 2, side, side), color, scale);
            FlashTheme.Hairline(g, 0, Height - 1, Width, Color.FromArgb(46, 64, 68));
        }
    }

    // ======================================================================
    // Nawigacja w lewej kolumnie
    // ======================================================================
    class NavItem : Control
    {
        bool _hover, _active;

        public Glyph Kind = Glyph.Dot;

        public bool Active
        {
            get { return _active; }
            set { _active = value; Invalidate(); }
        }

        public NavItem()
        {
            SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint |
                     ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw |
                     ControlStyles.Opaque, true);
            BackColor = FlashTheme.SidebarColor;
            Cursor = Cursors.Hand;
        }

        protected override void OnMouseEnter(EventArgs e) { _hover = true; base.OnMouseEnter(e); Invalidate(); }
        protected override void OnMouseLeave(EventArgs e) { _hover = false; base.OnMouseLeave(e); Invalidate(); }

        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = e.Graphics;
            float scale = FlashTheme.Scale(g);
            using (SolidBrush back = new SolidBrush(FlashTheme.SidebarColor))
                g.FillRectangle(back, ClientRectangle);

            int pad = FlashTheme.Px(10, scale);
            Rectangle body = new Rectangle(pad, FlashTheme.Px(2, scale), Math.Max(1, Width - pad * 2),
                                           Math.Max(1, Height - FlashTheme.Px(4, scale)));
            if (_active) FlashTheme.Fill(g, body, FlashTheme.Px(5, scale), Color.FromArgb(26, 38, 42));
            else if (_hover) FlashTheme.Fill(g, body, FlashTheme.Px(5, scale), Color.FromArgb(19, 27, 30));

            if (_active)
            {
                int barW = FlashTheme.Px(3, scale);
                int barH = Math.Max(1, body.Height - FlashTheme.Px(12, scale));
                FlashTheme.Fill(g, new Rectangle(body.X, body.Y + (body.Height - barH) / 2, barW, barH),
                                barW, FlashTheme.GoldColor);
            }

            Color color = _active ? FlashTheme.GoldColor : _hover ? FlashTheme.TextColor : FlashTheme.MutedColor;
            int side = FlashTheme.Px(17, scale);
            Rectangle icon = new Rectangle(body.X + FlashTheme.Px(14, scale), (Height - side) / 2, side, side);
            FlashTheme.Icon(g, Kind, icon, color, scale);
            Rectangle text = new Rectangle(icon.Right + FlashTheme.Px(11, scale), 0,
                                           Math.Max(1, body.Right - icon.Right - FlashTheme.Px(14, scale)), Height);
            FlashTheme.Left(g, Text, Font, text, color);
        }
    }

    // Strona tresci: nie ma wlasnego koloru, pokazuje tlo okna.
    class ShellPanel : Panel
    {
        public ShellPanel()
        {
            SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint |
                     ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw, true);
            BackColor = FlashTheme.ShellColor;
            ForeColor = FlashTheme.TextColor;
        }

        protected override void OnPaintBackground(PaintEventArgs e)
        {
            FlashTheme.ControlBackground(e.Graphics, this);
        }
    }

    // Pelny pas bez zaokraglen: lewa kolumna i pasek na dole okna.
    class FlashBand : Panel
    {
        public Color Fill = FlashTheme.SidebarColor;
        public bool TopRule, RightRule;

        public FlashBand()
        {
            SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint |
                     ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw, true);
            BackColor = FlashTheme.SidebarColor;
            ForeColor = FlashTheme.TextColor;
        }

        protected override void OnPaintBackground(PaintEventArgs e)
        {
            using (SolidBrush brush = new SolidBrush(Fill))
                e.Graphics.FillRectangle(brush, ClientRectangle);
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            base.OnPaint(e);
            Color rule = Color.FromArgb(38, 54, 58);
            if (TopRule) FlashTheme.Hairline(e.Graphics, 0, 0, Width, rule);
            if (RightRule)
                using (SolidBrush brush = new SolidBrush(rule))
                    e.Graphics.FillRectangle(brush, Width - 1, 0, 1, Height);
        }
    }

    // ======================================================================
    // Kafelek (karta)
    // ======================================================================
    class FlashPanel : Panel
    {
        public Color Fill = FlashTheme.CardColor;
        public Color Border = FlashTheme.BorderColor;
        public int Radius = 6;

        public FlashPanel()
        {
            SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint |
                     ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw, true);
            BackColor = FlashTheme.CardColor;
            ForeColor = FlashTheme.TextColor;
            Padding = new Padding(4);
        }

        protected override void OnPaintBackground(PaintEventArgs e)
        {
            FlashTheme.ControlBackground(e.Graphics, this);
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            FlashTheme.Card(e.Graphics, ClientRectangle, FlashTheme.Scale(e.Graphics), Fill, Border);
            base.OnPaint(e);
        }
    }

    // Maly naglowek sekcji: rozstrzelone wersaliki i cienka kreska.
    class FlashHeader : Label
    {
        public bool Rule = true;

        public FlashHeader()
        {
            SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint |
                     ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw, true);
            ForeColor = FlashTheme.FaintColor;
            TextAlign = ContentAlignment.MiddleLeft;
            AutoSize = false;
            Height = 20;
        }

        protected override void OnPaintBackground(PaintEventArgs e)
        {
            FlashTheme.ControlBackground(e.Graphics, this);
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = e.Graphics;
            float scale = FlashTheme.Scale(g);
            string text = (Text == null ? "" : Text).ToUpperInvariant();
            int end = FlashTheme.Spaced(g, text, Font, 0, ClientRectangle, ForeColor, FlashTheme.Px(1.4f, scale));
            if (Rule && end < Width - FlashTheme.Px(8, scale))
                FlashTheme.Hairline(g, end + FlashTheme.Px(8, scale), Height / 2,
                                    Width - end - FlashTheme.Px(8, scale), Color.FromArgb(34, 48, 52));
        }
    }

    // ======================================================================
    // Przyciski
    // ======================================================================
    enum ButtonLook { Ghost, Outline, Primary }

    class FlashButton : Button
    {
        bool _hover, _pressed, _keyboardPressed, _default;
        ButtonLook _look = ButtonLook.Outline;

        public Glyph Kind = Glyph.None;
        public bool AlignLeft;          // ikona i tekst przy lewej krawedzi (linki w kolumnie)

        public ButtonLook Look
        {
            get { return _look; }
            set { _look = value; Invalidate(); }
        }

        // Zgodnosc ze starym kodem: Primary = zlote, pelne wypelnienie.
        public bool Primary
        {
            get { return _look == ButtonLook.Primary; }
            set { Look = value ? ButtonLook.Primary : ButtonLook.Outline; }
        }

        public FlashButton()
        {
            SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint |
                     ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw |
                     ControlStyles.Opaque, true);
            FlatStyle = FlatStyle.Flat;
            FlatAppearance.BorderSize = 0;
            UseVisualStyleBackColor = false;
            ForeColor = FlashTheme.TextColor;
            BackColor = FlashTheme.CardColor;
            Cursor = Cursors.Hand;
        }

        public override void NotifyDefault(bool value)
        {
            _default = value;
            base.NotifyDefault(value);
            Invalidate();
        }

        protected override void OnMouseEnter(EventArgs e) { base.OnMouseEnter(e); _hover = true; Invalidate(); }
        protected override void OnMouseLeave(EventArgs e) { base.OnMouseLeave(e); _hover = false; Invalidate(); }
        protected override void OnMouseDown(MouseEventArgs e)
        {
            base.OnMouseDown(e);
            if (e.Button == MouseButtons.Left) { _pressed = true; Invalidate(); }
        }
        protected override void OnMouseUp(MouseEventArgs e) { _pressed = false; _keyboardPressed = false; base.OnMouseUp(e); Invalidate(); }
        protected override void OnMouseCaptureChanged(EventArgs e)
        {
            if (!Capture) _pressed = false;
            base.OnMouseCaptureChanged(e);
            Invalidate();
        }
        protected override void OnKeyDown(KeyEventArgs e)
        {
            if (e.KeyCode == Keys.Space) { _pressed = true; _keyboardPressed = true; }
            base.OnKeyDown(e);
            Invalidate();
        }
        protected override void OnKeyUp(KeyEventArgs e) { _pressed = false; _keyboardPressed = false; base.OnKeyUp(e); Invalidate(); }
        protected override void OnLostFocus(EventArgs e) { _pressed = false; _keyboardPressed = false; base.OnLostFocus(e); Invalidate(); }
        protected override void OnGotFocus(EventArgs e) { base.OnGotFocus(e); Invalidate(); }
        protected override void OnEnabledChanged(EventArgs e) { _pressed = false; base.OnEnabledChanged(e); Invalidate(); }
        protected override void OnPaintBackground(PaintEventArgs e) { }

        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = e.Graphics;
            FlashTheme.ControlBackground(g, this);
            float scale = FlashTheme.Scale(g);
            bool down = Enabled && _pressed && (_hover || _keyboardPressed);
            bool hot = Enabled && _hover;
            int radius = FlashTheme.Px(5, scale);
            Rectangle bounds = ClientRectangle;
            Color fore;

            if (_look == ButtonLook.Primary)
            {
                Color a = Enabled ? (down ? FlashTheme.GoldDeepColor : FlashTheme.GoldColor) : Color.FromArgb(78, 88, 86);
                Color b = Enabled ? (hot ? FlashTheme.GoldColor : FlashTheme.GoldDeepColor) : Color.FromArgb(62, 72, 71);
                SmoothingMode mode = g.SmoothingMode;
                g.SmoothingMode = SmoothingMode.AntiAlias;
                using (GraphicsPath path = FlashTheme.Round(bounds, radius))
                using (LinearGradientBrush brush = new LinearGradientBrush(
                    new Rectangle(bounds.X, bounds.Y, Math.Max(1, bounds.Width), Math.Max(1, bounds.Height)),
                    a, b, LinearGradientMode.Vertical))
                    g.FillPath(brush, path);
                g.SmoothingMode = mode;
                if (Enabled && hot)
                    FlashTheme.Outline(g, bounds, radius, Color.FromArgb(150, 255, 226, 160), 1f);
                fore = Enabled ? Color.FromArgb(28, 22, 8) : Color.FromArgb(150, 158, 156);
            }
            else if (_look == ButtonLook.Outline)
            {
                Color fill = down ? Color.FromArgb(34, 48, 52) : hot ? Color.FromArgb(29, 41, 45) : FlashTheme.CardColor;
                FlashTheme.Fill(g, bounds, radius, fill);
                FlashTheme.Outline(g, bounds, radius,
                    hot ? Color.FromArgb(86, 110, 112) : FlashTheme.BorderColor, 1f);
                fore = Enabled ? (hot ? FlashTheme.TextColor : ForeColor) : FlashTheme.FaintColor;
            }
            else
            {
                if (down) FlashTheme.Fill(g, bounds, radius, Color.FromArgb(30, 42, 46));
                else if (hot) FlashTheme.Fill(g, bounds, radius, Color.FromArgb(24, 34, 38));
                fore = Enabled ? (hot ? FlashTheme.TextColor : FlashTheme.MutedColor) : FlashTheme.FaintColor;
            }
            if (_default && Enabled && _look != ButtonLook.Primary)
                FlashTheme.Outline(g, bounds, radius, Color.FromArgb(120, FlashTheme.GoldColor), 1f);

            Rectangle text = bounds;
            int inset = FlashTheme.Px(8, scale);
            text.Inflate(-inset, 0);
            if (Kind != Glyph.None)
            {
                int side = FlashTheme.Px(15, scale);
                int gap = FlashTheme.Px(7, scale);
                Size size = TextRenderer.MeasureText(g, Text, Font, new Size(int.MaxValue, int.MaxValue),
                                                     TextFormatFlags.NoPadding | TextFormatFlags.NoPrefix);
                int block = side + gap + size.Width;
                int left = AlignLeft ? bounds.X + inset : bounds.X + Math.Max(inset, (bounds.Width - block) / 2);
                if (down) left += FlashTheme.Px(1, scale);
                FlashTheme.Icon(g, Kind, new Rectangle(left, (Height - side) / 2, side, side), fore, scale);
                text = new Rectangle(left + side + gap, 0, Math.Max(1, bounds.Right - inset - left - side - gap), Height);
                FlashTheme.Left(g, Text, Font, text, fore);
            }
            else
            {
                if (down) text.Offset(0, FlashTheme.Px(1, scale));
                FlashTheme.Center(g, Text, Font, text, fore);
            }
            if (Focused && ShowFocusCues)
                FlashTheme.Outline(g, Rectangle.Inflate(bounds, -FlashTheme.Px(3, scale), -FlashTheme.Px(3, scale)),
                                   radius, Color.FromArgb(90, FlashTheme.GoldColor), 1f);
        }
    }

    // ======================================================================
    // Checkbox
    // ======================================================================
    class FlashCheckBox : CheckBox
    {
        bool _hover;

        public FlashCheckBox()
        {
            SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint |
                     ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw |
                     ControlStyles.Opaque, true);
            UseVisualStyleBackColor = false;
            BackColor = FlashTheme.CardColor;
            ForeColor = FlashTheme.TextColor;
            Cursor = Cursors.Hand;
        }

        protected override void OnMouseEnter(EventArgs e) { _hover = true; base.OnMouseEnter(e); Invalidate(); }
        protected override void OnMouseLeave(EventArgs e) { _hover = false; base.OnMouseLeave(e); Invalidate(); }
        protected override void OnCheckedChanged(EventArgs e) { base.OnCheckedChanged(e); Invalidate(); }
        protected override void OnCheckStateChanged(EventArgs e) { base.OnCheckStateChanged(e); Invalidate(); }
        protected override void OnGotFocus(EventArgs e) { base.OnGotFocus(e); Invalidate(); }
        protected override void OnLostFocus(EventArgs e) { base.OnLostFocus(e); Invalidate(); }
        protected override void OnPaintBackground(PaintEventArgs e) { }

        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = e.Graphics;
            FlashTheme.ControlBackground(g, this);
            float scale = FlashTheme.Scale(g);
            int side = FlashTheme.Px(16, scale);
            int gap = FlashTheme.Px(9, scale);
            Rectangle box = new Rectangle(0, (Height - side) / 2, side, side);
            Rectangle text = new Rectangle(side + gap, 0, Math.Max(0, Width - side - gap), Height);
            if (RightToLeft == RightToLeft.Yes)
            {
                box.X = Width - side;
                text.X = 0;
            }

            bool on = CheckState != CheckState.Unchecked;
            int radius = FlashTheme.Px(4, scale);
            if (on && Enabled)
            {
                FlashTheme.Fill(g, box, radius, FlashTheme.GoldColor);
                FlashTheme.Icon(g, CheckState == CheckState.Indeterminate ? Glyph.Minimize : Glyph.Check,
                                Rectangle.Inflate(box, -FlashTheme.Px(3, scale), -FlashTheme.Px(3, scale)),
                                Color.FromArgb(28, 22, 8), scale);
            }
            else
            {
                FlashTheme.Fill(g, box, radius, Color.FromArgb(16, 23, 26));
                FlashTheme.Outline(g, box, radius,
                    Enabled && _hover ? Color.FromArgb(120, 142, 140) : FlashTheme.BorderColor, 1f);
                if (on)
                    FlashTheme.Icon(g, Glyph.Check, Rectangle.Inflate(box, -FlashTheme.Px(3, scale),
                        -FlashTheme.Px(3, scale)), FlashTheme.FaintColor, scale);
            }

            Color fore = !Enabled ? FlashTheme.FaintColor : _hover ? FlashTheme.TextColor : ForeColor;
            FlashTheme.Left(g, Text, Font, text, fore);
            if (Focused && ShowFocusCues && text.Width > 0 && text.Height > 0)
                FlashTheme.Outline(g, new Rectangle(text.X - FlashTheme.Px(3, scale), FlashTheme.Px(2, scale),
                    Math.Max(1, text.Width), Math.Max(1, Height - FlashTheme.Px(4, scale))),
                    FlashTheme.Px(3, scale), Color.FromArgb(80, FlashTheme.GoldColor), 1f);
        }
    }

    // Pasek z obrazkiem launcher-banner.png (jesli lezy obok exe).
    class Hero : Control
    {
        public Image Picture;

        public Hero()
        {
            SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint |
                     ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw, true);
        }

        protected override void OnPaintBackground(PaintEventArgs e)
        {
            FlashTheme.ControlBackground(e.Graphics, this);
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = e.Graphics;
            float scale = FlashTheme.Scale(g);
            int radius = FlashTheme.Px(6, scale);
            Rectangle bounds = ClientRectangle;
            FlashTheme.Fill(g, bounds, radius, FlashTheme.CardColor);
            if (Picture != null)
            {
                GraphicsState saved = g.Save();
                try
                {
                    g.SmoothingMode = SmoothingMode.AntiAlias;
                    g.InterpolationMode = InterpolationMode.HighQualityBicubic;
                    using (GraphicsPath path = FlashTheme.Round(bounds, radius))
                    {
                        g.SetClip(path, CombineMode.Intersect);
                        // Obrazek wypelnia pasek i jest przycinany, nie rozciagany.
                        double zoom = Math.Max((double)bounds.Width / Picture.Width,
                                               (double)bounds.Height / Picture.Height);
                        int width = (int)Math.Round(Picture.Width * zoom);
                        int height = (int)Math.Round(Picture.Height * zoom);
                        g.DrawImage(Picture, new Rectangle(bounds.X + (bounds.Width - width) / 2,
                            bounds.Y + (bounds.Height - height) / 2, width, height));
                        using (LinearGradientBrush shade = new LinearGradientBrush(bounds,
                            Color.FromArgb(0, 8, 12, 14), Color.FromArgb(190, 8, 12, 14), LinearGradientMode.Vertical))
                            g.FillRectangle(shade, bounds);
                    }
                }
                finally { g.Restore(saved); }
            }
            FlashTheme.Outline(g, bounds, radius, FlashTheme.BorderColor, 1f);
        }
    }

    // Cienki suwak rysowany po naszej stronie. Natywny ListBox czy RichTextBox
    // wystawia w ciemnym panelu jasny pasek Windows, ktorego nie da sie pomalowac.
    class ScrollView : Control
    {
        protected int Offset;
        bool _dragging;
        int _grabY, _grabOffset;

        public ScrollView()
        {
            SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint |
                     ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw |
                     ControlStyles.Opaque, true);
            BackColor = FlashTheme.CardColor;
            ForeColor = FlashTheme.TextColor;
        }

        protected virtual int ContentHeight() { return 0; }
        protected virtual int Step() { return 3 * Math.Max(1, Font.Height); }

        public int MaxOffset()
        {
            return Math.Max(0, ContentHeight() - Height);
        }

        public void ScrollBy(int lines)
        {
            int next = Math.Max(0, Math.Min(MaxOffset(), Offset - lines * Step()));
            if (next == Offset) return;
            Offset = next;
            Invalidate();
        }

        public void ScrollTop()
        {
            Offset = 0;
            Invalidate();
        }

        protected Rectangle BarTrack(float scale)
        {
            int width = FlashTheme.Px(4, scale);
            return new Rectangle(Width - width - FlashTheme.Px(2, scale), 0, width, Height);
        }

        protected void PaintScrollBar(Graphics graphics, float scale)
        {
            int content = ContentHeight();
            if (content <= Height) return;
            Rectangle track = BarTrack(scale);
            FlashTheme.Fill(graphics, track, track.Width / 2, Color.FromArgb(18, 26, 29));
            int thumb = Math.Max(FlashTheme.Px(24, scale), Height * Height / content);
            int span = Math.Max(1, Height - thumb);
            int top = (int)Math.Round((double)Offset / Math.Max(1, MaxOffset()) * span);
            FlashTheme.Fill(graphics, new Rectangle(track.X, top, track.Width, thumb),
                            track.Width / 2, Color.FromArgb(62, 84, 88));
        }

        protected override void OnMouseDown(MouseEventArgs e)
        {
            base.OnMouseDown(e);
            using (Graphics g = CreateGraphics())
            {
                Rectangle track = BarTrack(FlashTheme.Scale(g));
                track.Inflate(FlashTheme.Px(4, FlashTheme.Scale(g)), 0);
                if (e.Button != MouseButtons.Left || !track.Contains(e.Location) || ContentHeight() <= Height) return;
            }
            _dragging = true;
            _grabY = e.Y;
            _grabOffset = Offset;
            Capture = true;
        }

        protected override void OnMouseMove(MouseEventArgs e)
        {
            base.OnMouseMove(e);
            if (!_dragging) return;
            int content = ContentHeight();
            if (content <= Height) return;
            Offset = Math.Max(0, Math.Min(MaxOffset(), _grabOffset + (e.Y - _grabY) * content / Math.Max(1, Height)));
            Invalidate();
        }

        protected override void OnMouseUp(MouseEventArgs e)
        {
            _dragging = false;
            Capture = false;
            base.OnMouseUp(e);
        }
    }

    // Zawijany tekst z wlasnym przewijaniem (tresc wpisu z aktualnosci).
    class TextView : ScrollView
    {
        const TextFormatFlags Flags = TextFormatFlags.WordBreak | TextFormatFlags.NoPrefix |
                                      TextFormatFlags.NoPadding;

        public TextView()
        {
            Padding = new Padding(2);
        }

        public override string Text
        {
            get { return base.Text; }
            set { base.Text = value; ScrollTop(); }
        }

        int TextWidth()
        {
            return Math.Max(1, Width - Padding.Horizontal - FlashTheme.Px(14, 1f));
        }

        int Measure(Graphics graphics)
        {
            if (string.IsNullOrEmpty(Text)) return 0;
            return TextRenderer.MeasureText(graphics, Text, Font, new Size(TextWidth(), int.MaxValue), Flags).Height
                   + Padding.Vertical;
        }

        protected override int ContentHeight()
        {
            if (string.IsNullOrEmpty(Text) || !IsHandleCreated) return 0;
            using (Graphics g = CreateGraphics()) return Measure(g);
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = e.Graphics;
            float scale = FlashTheme.Scale(g);
            using (SolidBrush back = new SolidBrush(BackColor))
                g.FillRectangle(back, ClientRectangle);
            if (!string.IsNullOrEmpty(Text))
            {
                // Wysokosc prostokata musi byc policzona - GDI+ gubi tekst,
                // gdy dostanie ramke wysokosci int.MaxValue.
                int height = Math.Max(Height, Measure(g));
                Rectangle box = new Rectangle(Padding.Left, Padding.Top - Offset, TextWidth(), height);
                TextRenderer.DrawText(g, Text, Font, box, ForeColor, Flags);
            }
            PaintScrollBar(g, scale);
        }
    }

    // Lista wpisow rysowana po naszej stronie; wiersz maluje okno (DrawRow).
    class NewsList : ScrollView
    {
        public readonly List<object> Items = new List<object>();
        public Action<Graphics, Rectangle, object, bool, bool> DrawRow;
        public int RowHeight = 44;

        int _selected = -1, _hover = -1;

        public event EventHandler SelectedIndexChanged;

        public NewsList()
        {
            Cursor = Cursors.Hand;
        }

        public int SelectedIndex
        {
            get { return _selected; }
            set
            {
                int next = value < 0 || value >= Items.Count ? -1 : value;
                if (next == _selected) return;
                _selected = next;
                EnsureVisible(next);
                Invalidate();
                if (SelectedIndexChanged != null) SelectedIndexChanged(this, EventArgs.Empty);
            }
        }

        public object SelectedItem
        {
            get { return _selected >= 0 && _selected < Items.Count ? Items[_selected] : null; }
        }

        public void Reset()
        {
            _selected = -1;
            _hover = -1;
            Offset = 0;
            Invalidate();
        }

        void EnsureVisible(int index)
        {
            if (index < 0) return;
            int top = index * RowHeight;
            if (top < Offset) Offset = top;
            else if (top + RowHeight > Offset + Height) Offset = top + RowHeight - Height;
            Offset = Math.Max(0, Math.Min(MaxOffset(), Offset));
        }

        protected override int ContentHeight() { return Items.Count * RowHeight; }
        protected override int Step() { return RowHeight; }

        int IndexAt(int y)
        {
            int index = (y + Offset) / Math.Max(1, RowHeight);
            return index >= 0 && index < Items.Count ? index : -1;
        }

        protected override void OnMouseMove(MouseEventArgs e)
        {
            base.OnMouseMove(e);
            int index = IndexAt(e.Y);
            if (index == _hover) return;
            _hover = index;
            Invalidate();
        }

        protected override void OnMouseLeave(EventArgs e)
        {
            base.OnMouseLeave(e);
            _hover = -1;
            Invalidate();
        }

        protected override void OnMouseDown(MouseEventArgs e)
        {
            base.OnMouseDown(e);
            if (e.Button != MouseButtons.Left) return;
            int index = IndexAt(e.Y);
            if (index >= 0) SelectedIndex = index;
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = e.Graphics;
            float scale = FlashTheme.Scale(g);
            using (SolidBrush back = new SolidBrush(BackColor))
                g.FillRectangle(back, ClientRectangle);
            if (DrawRow != null)
                for (int i = 0; i < Items.Count; i++)
                {
                    Rectangle row = new Rectangle(0, i * RowHeight - Offset, Width, RowHeight);
                    if (row.Bottom < 0) continue;
                    if (row.Top > Height) break;
                    DrawRow(g, row, Items[i], i == _selected, i == _hover);
                }
            PaintScrollBar(g, scale);
        }
    }

    // ======================================================================
    // Lista rozwijana - zostaje natywna (klawiatura, popup), wlasna jest tylko twarz
    // ======================================================================
    class FlashComboBox : ComboBox
    {
        bool _hover;

        public FlashComboBox()
        {
            DropDownStyle = ComboBoxStyle.DropDownList;
            DrawMode = DrawMode.OwnerDrawFixed;
            FlatStyle = FlatStyle.Flat;
            BackColor = FlashTheme.CardColor;
            ForeColor = FlashTheme.TextColor;
        }

        protected override void OnMouseEnter(EventArgs e) { _hover = true; base.OnMouseEnter(e); Invalidate(); }
        protected override void OnMouseLeave(EventArgs e) { _hover = false; base.OnMouseLeave(e); Invalidate(); }
        protected override void OnDropDown(EventArgs e) { base.OnDropDown(e); Invalidate(); }
        protected override void OnDropDownClosed(EventArgs e) { base.OnDropDownClosed(e); Invalidate(); }
        protected override void OnSelectedIndexChanged(EventArgs e) { base.OnSelectedIndexChanged(e); Invalidate(); }
        protected override void OnGotFocus(EventArgs e) { base.OnGotFocus(e); Invalidate(); }
        protected override void OnLostFocus(EventArgs e) { base.OnLostFocus(e); Invalidate(); }

        protected override void OnDrawItem(DrawItemEventArgs e)
        {
            bool selected = (e.State & DrawItemState.Selected) != 0;
            using (SolidBrush back = new SolidBrush(selected ? Color.FromArgb(34, 48, 52) : FlashTheme.PanelColor))
                e.Graphics.FillRectangle(back, e.Bounds);
            if (e.Index >= 0 && e.Index < Items.Count)
            {
                Rectangle text = e.Bounds;
                text.Inflate(-FlashTheme.Px(6, FlashTheme.Scale(e.Graphics)), 0);
                FlashTheme.Left(e.Graphics, GetItemText(Items[e.Index]), e.Font, text,
                                selected ? FlashTheme.GoldColor : ForeColor);
            }
            base.OnDrawItem(e);
        }

        void DrawClosed(Graphics graphics)
        {
            if (DropDownStyle != ComboBoxStyle.DropDownList) return;
            float scale = FlashTheme.Scale(graphics);
            FlashTheme.ControlBackground(graphics, this);
            int radius = FlashTheme.Px(5, scale);
            Rectangle bounds = ClientRectangle;
            FlashTheme.Fill(graphics, bounds, radius,
                DroppedDown ? Color.FromArgb(34, 48, 52) : _hover ? Color.FromArgb(29, 41, 45) : FlashTheme.CardColor);
            FlashTheme.Outline(graphics, bounds, radius,
                DroppedDown || _hover ? Color.FromArgb(86, 110, 112) : FlashTheme.BorderColor, 1f);

            int pad = FlashTheme.Px(10, scale);
            int arrow = FlashTheme.Px(14, scale);
            Rectangle chevron = new Rectangle(Width - pad - arrow, (Height - arrow) / 2, arrow, arrow);
            FlashTheme.Icon(graphics, Glyph.Chevron, chevron,
                            Enabled ? FlashTheme.MutedColor : FlashTheme.FaintColor, scale);
            Rectangle text = new Rectangle(pad, 0, Math.Max(0, chevron.Left - pad - FlashTheme.Px(4, scale)), Height);
            FlashTheme.Left(graphics, Text, Font, text, Enabled ? ForeColor : FlashTheme.FaintColor);
            if (Focused && ShowFocusCues && !DroppedDown)
                FlashTheme.Outline(graphics, Rectangle.Inflate(bounds, -FlashTheme.Px(3, scale), -FlashTheme.Px(3, scale)),
                                   radius, Color.FromArgb(90, FlashTheme.GoldColor), 1f);
        }

        protected override void WndProc(ref Message message)
        {
            base.WndProc(ref message);
            if (IsDisposed || !IsHandleCreated) return;
            // Natywny ComboBox ma wlasny cykl rysowania; malujemy twarz po nim.
            if (message.Msg == 0x000f) // WM_PAINT
                using (Graphics graphics = Graphics.FromHwnd(Handle)) DrawClosed(graphics);
            else if ((message.Msg == 0x0317 || message.Msg == 0x0318) && message.WParam != IntPtr.Zero)
                using (Graphics graphics = Graphics.FromHdc(message.WParam)) DrawClosed(graphics);
        }
    }
}
