# Flycam Phường Bình Tân -> ảnh chèn AutoCAD đúng tọa độ VN-2000 (KTT 105°45', múi 3°)
# Được gọi từ lệnh FLYCAM (flycam_vn2000.lsp). Chạy được trên mọi máy Windows 10/11 (PowerShell 5.1 có sẵn).
param([double]$E1, [double]$N1, [double]$E2, [double]$N2, [string]$OutDir, [int]$Z = 20, [int]$U = 2, [string]$ResFile = '', [string]$Mode = 'tai', [string]$ReqFile = '')
$ErrorActionPreference = 'Stop'
try { $Host.UI.RawUI.WindowTitle = 'FL - Flycam VN-2000 - dang tai anh' } catch {}
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
[Net.ServicePointManager]::DefaultConnectionLimit = 200   # mặc định Windows chỉ 2 kết nối/máy chủ -> tải song song 200 ô
[Net.ServicePointManager]::Expect100Continue = $false
Add-Type -AssemblyName System.Drawing
# Làm sắc nét (unsharp mask) nhanh bằng C#: giúp ảnh phóng to trong CAD rõ cạnh nhà, mép đường
Add-Type -ReferencedAssemblies ([System.Drawing.Bitmap].Assembly.Location) -TypeDefinition @"
using System; using System.Collections.Generic; using System.Drawing; using System.Drawing.Imaging; using System.Runtime.InteropServices;
public static class FcSharp {
  public static void Unsharp(Bitmap b, double amt, int passes) {
    Rectangle r = new Rectangle(0, 0, b.Width, b.Height);
    BitmapData d = b.LockBits(r, ImageLockMode.ReadWrite, PixelFormat.Format24bppRgb);
    int st = d.Stride, w = b.Width, h = b.Height, n = st * h;
    byte[] s = new byte[n]; Marshal.Copy(d.Scan0, s, 0, n);
    byte[] bl = (byte[])s.Clone(), t = new byte[n];
    for (int p = 0; p < passes; p++) {
      for (int y = 0; y < h; y++) { int row = y * st; for (int x = 0; x < w; x++) { int i = row + x * 3, l = x > 0 ? i - 3 : i, q = x < w - 1 ? i + 3 : i;
        for (int c = 0; c < 3; c++) t[i + c] = (byte)((bl[l + c] + 2 * bl[i + c] + bl[q + c] + 2) >> 2); } }
      for (int y = 0; y < h; y++) { int row = y * st; for (int x = 0; x < w; x++) { int i = row + x * 3, u = y > 0 ? i - st : i, dn = y < h - 1 ? i + st : i;
        for (int c = 0; c < 3; c++) bl[i + c] = (byte)((t[u + c] + 2 * t[i + c] + t[dn + c] + 2) >> 2); } }
    }
    for (int y = 0; y < h; y++) { int row = y * st; for (int x = 0; x < w * 3; x++) { int i = row + x; double v = s[i] + amt * (s[i] - bl[i]); s[i] = (byte)(v < 0 ? 0 : (v > 255 ? 255 : v)); } }
    Marshal.Copy(s, 0, d.Scan0, n); b.UnlockBits(d);
  }
}
public static class FcTrace {
  // Dò mép đối tượng (mái nhà, mộ...) quanh điểm bấm (sx, sy) trên ảnh; ps = mét/điểm ảnh.
  // Trả về đa giác [x0,y0,x1,y1,...] theo điểm ảnh của ảnh gốc, hoặc null.
  public static double[] Trace(Bitmap bmp, int sx, int sy, double ps) {
    int R = (int)Math.Min(500, Math.Max(80, 35.0 / ps));
    int x0 = Math.Max(0, sx - R), y0 = Math.Max(0, sy - R), x1 = Math.Min(bmp.Width, sx + R), y1 = Math.Min(bmp.Height, sy + R);
    int W = x1 - x0, H = y1 - y0; if (W < 10 || H < 10) return null;
    Rectangle rc = new Rectangle(x0, y0, W, H);
    BitmapData d = bmp.LockBits(rc, ImageLockMode.ReadOnly, PixelFormat.Format24bppRgb);
    byte[] raw = new byte[d.Stride * H]; Marshal.Copy(d.Scan0, raw, 0, raw.Length); int st = d.Stride; bmp.UnlockBits(d);
    // màu làm mượt (bỏ nhiễu sóng tôn, vân ngói) + độ dốc màu (mép)
    float[] L = new float[W * H], A = new float[W * H], B = new float[W * H];
    for (int y = 0; y < H; y++) for (int x = 0; x < W; x++) { int i = y * st + x * 3; float b = raw[i], g = raw[i + 1], r = raw[i + 2];
      L[y * W + x] = 0.299f * r + 0.587f * g + 0.114f * b; A[y * W + x] = r - g; B[y * W + x] = (r + g) / 2 - b; }
    int rs = Math.Max(1, (int)Math.Round(0.12 / ps));
    L = Box(L, W, H, rs); A = Box(A, W, H, rs); B = Box(B, W, H, rs);
    float[] G = new float[W * H];
    for (int y = 1; y < H - 1; y++) for (int x = 1; x < W - 1; x++) { int i = y * W + x;
      float gx = D(L, A, B, i + 1, i - 1) + 0.5f * (D(L, A, B, i - W + 1, i - W - 1) + D(L, A, B, i + W + 1, i + W - 1));
      float gy = D(L, A, B, i + W, i - W) + 0.5f * (D(L, A, B, i + W + 1, i - W + 1) + D(L, A, B, i + W - 1, i - W - 1));
      G[i] = (float)Math.Sqrt(gx * gx + gy * gy); }
    int cx = sx - x0, cy = sy - y0;
    // màu hạt giống = trung bình 5x5 quanh điểm bấm
    double mL = 0, mA = 0, mB = 0; int c = 0;
    for (int yy = -2; yy <= 2; yy++) for (int xx = -2; xx <= 2; xx++) { int px = cx + xx, py = cy + yy; if (px < 0 || py < 0 || px >= W || py >= H) continue; int i = py * W + px; mL += L[i]; mA += A[i]; mB += B[i]; c++; }
    mL /= c; mA /= c; mB /= c;
    // ngưỡng mép tự động theo độ dốc trung vị quanh điểm
    float[] gs = new float[W * H]; Array.Copy(G, gs, G.Length); Array.Sort(gs); float gmed = gs[gs.Length / 2];
    double maxArea = 1500.0 / (ps * ps), minArea = 0.4 / (ps * ps);
    bool[] reg = null; double tol = 34; int area = 0;
    for (int it = 0; it < 7; it++) {
      reg = Grow(L, A, B, G, W, H, cx, cy, mL, mA, mB, tol, Math.Max(18, gmed * 3.0) * (tol / 34.0), out area, (int)maxArea);
      bool touch = TouchBorder(reg, W, H);
      if (area > 0 && area < maxArea && !touch) break;
      tol *= 0.8;
    }
    if (area < minArea) return null;
    // đóng lỗ nhỏ (bóng cây, vật trên mái), lấp lỗ trong
    int k = Math.Max(1, (int)Math.Round(0.25 / ps));
    reg = Erode(Dilate(reg, W, H, k), W, H, k);
    reg = Dilate(Erode(reg, W, H, k), W, H, k);
    FillHoles(reg, W, H);
    reg = Largest(reg, W, H, cx, cy);
    if (reg == null) return null;
    List<double[]> ct = Contour(reg, W, H); if (ct == null || ct.Count < 8) return null;
    List<double[]> sp = DP(ct, Math.Max(2.0, 0.22 / ps));
    double[] poly = Ortho(sp, reg, W, H, ps);
    if (poly == null) return null;
    for (int i = 0; i < poly.Length; i += 2) { poly[i] += x0; poly[i + 1] += y0; }
    return poly;
  }

  // Quét cả khung (px0,py0)-(px1,py1): tự tách mọi vùng cùng màu có mép rõ (mái, mộ, sân...), bỏ cây cỏ / bóng tối.
  public static List<double[]> TraceAll(Bitmap bmp, int px0, int py0, int px1, int py1, double ps) {
    List<double[]> res = new List<double[]>();
    int x0 = Math.Max(0, Math.Min(px0, px1)), y0 = Math.Max(0, Math.Min(py0, py1)), x1 = Math.Min(bmp.Width, Math.Max(px0, px1)), y1 = Math.Min(bmp.Height, Math.Max(py0, py1));
    int W = x1 - x0, H = y1 - y0; if (W < 10 || H < 10) return res;
    BitmapData d = bmp.LockBits(new Rectangle(x0, y0, W, H), ImageLockMode.ReadOnly, PixelFormat.Format24bppRgb);
    byte[] raw = new byte[d.Stride * H]; Marshal.Copy(d.Scan0, raw, 0, raw.Length); int st = d.Stride; bmp.UnlockBits(d);
    float[] L = new float[W * H], A = new float[W * H], B = new float[W * H];
    for (int y = 0; y < H; y++) for (int x = 0; x < W; x++) { int i = y * st + x * 3; float b = raw[i], g = raw[i + 1], r = raw[i + 2];
      L[y * W + x] = 0.299f * r + 0.587f * g + 0.114f * b; A[y * W + x] = r - g; B[y * W + x] = (r + g) / 2 - b; }
    // làm mượt mạnh (ảnh CAD đã được làm nét -> vân mái tôn/ngói giả làm mép)
    int rs = Math.Max(1, (int)Math.Round(0.2 / ps));
    float[] Ls = Box(Box(L, W, H, rs), W, H, rs), As = Box(Box(A, W, H, rs), W, H, rs), Bs = Box(Box(B, W, H, rs), W, H, rs);
    float[] G = new float[W * H];
    for (int y = 1; y < H - 1; y++) for (int x = 1; x < W - 1; x++) { int i = y * W + x;
      float gx = D(Ls, As, Bs, i + 1, i - 1) + 0.5f * (D(Ls, As, Bs, i - W + 1, i - W - 1) + D(Ls, As, Bs, i + W + 1, i + W - 1));
      float gy = D(Ls, As, Bs, i + W, i - W) + 0.5f * (D(Ls, As, Bs, i + W + 1, i - W + 1) + D(Ls, As, Bs, i + W - 1, i - W - 1));
      G[i] = (float)Math.Sqrt(gx * gx + gy * gy); }
    float[] gs = (float[])G.Clone(); Array.Sort(gs); float gmed = gs[gs.Length / 2];
    float gthr = Math.Max(18, gmed * 3.0f);
    int[] lab = new int[W * H]; int[] q = new int[W * H];
    double minArea = 0.4 / (ps * ps), maxArea = Math.Min(3000.0 / (ps * ps), W * H * 0.6);
    int step = Math.Max(2, (int)Math.Round(0.25 / ps)), id = 0, k = Math.Max(1, (int)Math.Round(0.2 / ps));
    // nền cây cỏ / bóng tối (dùng cho lượt 2)
    bool[] veg = new bool[W * H];
    for (int i = 0; i < veg.Length; i++) veg[i] = (As[i] < -3 && Bs[i] > -4 && Ls[i] < 215) || Ls[i] < 45;
    List<double[]> polA = new List<double[]>(); List<int> idA = new List<int>();
    // ---- lượt 1: vùng cùng màu có mép rõ (mái nhà, sân, mặt bê tông...) ----
    for (int sy = step / 2; sy < H; sy += step) for (int sx = step / 2; sx < W; sx += step) {
      int s0 = sy * W + sx; if (lab[s0] != 0 || G[s0] > gthr || veg[s0]) continue;
      id++; double mL = Ls[s0], mA = As[s0], mB = Bs[s0], sL = 0, sA = 0, sB = 0; int qh = 0, qt = 0, area = 0;
      int bx0 = sx, by0 = sy, bx1 = sx, by1 = sy;
      lab[s0] = id; q[qt++] = s0;
      while (qh < qt) {
        int i = q[qh++]; int x = i % W, y = i / W; area++; sL += Ls[i]; sA += As[i]; sB += Bs[i];
        if (x < bx0) bx0 = x; if (x > bx1) bx1 = x; if (y < by0) by0 = y; if (y > by1) by1 = y;
        if ((area & 127) == 0) { mL = 0.6 * mL + 0.4 * sL / area; mA = 0.6 * mA + 0.4 * sA / area; mB = 0.6 * mB + 0.4 * sB / area; }
        for (int n = 0; n < 4; n++) {
          int nx = x + (n == 0 ? 1 : n == 1 ? -1 : 0), ny = y + (n == 2 ? 1 : n == 3 ? -1 : 0);
          if (nx < 0 || ny < 0 || nx >= W || ny >= H) continue; int j = ny * W + nx; if (lab[j] != 0) continue;
          double dl = Ls[j] - mL, da = (As[j] - mA) * 0.8, db = (Bs[j] - mB) * 0.8;
          if (Math.Sqrt(dl * dl + da * da + db * db) > 34 || G[j] > gthr) continue;
          lab[j] = id; q[qt++] = j;
        }
      }
      if (area < minArea || area > maxArea) continue;
      double aL = sL / area, aA = sA / area, aB = sB / area;
      if (aA < -3 && aB > -4) continue;          // cây cỏ
      if (aL < 45) continue;                     // bóng tối
      double[] poly = Shape(lab, id, W, H, bx0, by0, bx1, by1, k, ps, minArea, true);
      if (poly == null) continue;
      for (int i = 0; i < poly.Length; i += 2) { poly[i] += x0; poly[i + 1] += y0; }
      polA.Add(poly); idA.Add(id);
    }
    // ---- lượt 2: vật nằm giữa nền cây cỏ (mộ, chòi, bia...) lấy trọn cả khối ----
    int[] lb2 = new int[W * H]; int id2 = 0; bool[] drop = new bool[id + 1];
    for (int s0 = 0; s0 < W * H; s0++) {
      if (veg[s0] || lb2[s0] != 0) continue;
      id2++; int qh = 0, qt = 0, area = 0, edge = 0, edgeVeg = 0, bx0 = W, by0 = H, bx1 = 0, by1 = 0;
      lb2[s0] = id2; q[qt++] = s0;
      while (qh < qt) {
        int i = q[qh++]; int x = i % W, y = i / W; area++;
        if (x < bx0) bx0 = x; if (x > bx1) bx1 = x; if (y < by0) by0 = y; if (y > by1) by1 = y;
        for (int n = 0; n < 4; n++) {
          int nx = x + (n == 0 ? 1 : n == 1 ? -1 : 0), ny = y + (n == 2 ? 1 : n == 3 ? -1 : 0);
          if (nx < 0 || ny < 0 || nx >= W || ny >= H) { edge++; continue; }
          int j = ny * W + nx;
          if (veg[j]) { edge++; edgeVeg++; continue; }
          if (lb2[j] == 0) { lb2[j] = id2; q[qt++] = j; }
        }
      }
      double am2 = area * ps * ps;
      if (am2 < 0.4 || am2 > 150 || edge == 0 || edgeVeg < 0.6 * edge) continue;   // chỉ lấy vật nhỏ nằm giữa cây cỏ
      double[] poly = Shape(lb2, id2, W, H, bx0, by0, bx1, by1, Math.Max(1, k / 2), ps, minArea, false);
      if (poly == null) continue;
      // bỏ các mảnh lượt 1 nằm trong khối này (tránh vẽ trùng)
      for (int t = 0; t < idA.Count; t++) { if (drop[idA[t]]) continue; int inC = 0, tot = 0;
        for (int yy = by0; yy <= by1; yy++) for (int xx = bx0; xx <= bx1; xx++) { int i = yy * W + xx; if (lab[i] == idA[t]) { tot++; if (lb2[i] == id2) inC++; } }
        if (tot > 0 && inC > 0.6 * tot) drop[idA[t]] = true; }
      for (int i = 0; i < poly.Length; i += 2) { poly[i] += x0; poly[i + 1] += y0; }
      res.Add(poly);
    }
    for (int t = 0; t < polA.Count; t++) if (!drop[idA[t]]) res.Add(polA[t]);
    return res;
  }
  // từ nhãn vùng -> đa giác đã nắn (đóng lỗ, lấy khối lớn nhất, viền, đơn giản hóa, vuông góc)
  static double[] Shape(int[] lab, int id, int W, int H, int bx0, int by0, int bx1, int by1, int k, double ps, double minArea, bool filt) {
    int m = k + 2, wx0 = Math.Max(0, bx0 - m), wy0 = Math.Max(0, by0 - m), wx1 = Math.Min(W - 1, bx1 + m), wy1 = Math.Min(H - 1, by1 + m);
    int w2 = wx1 - wx0 + 1, h2 = wy1 - wy0 + 1; bool[] reg = new bool[w2 * h2];
    for (int y = wy0; y <= wy1; y++) for (int x = wx0; x <= wx1; x++) if (lab[y * W + x] == id) reg[(y - wy0) * w2 + (x - wx0)] = true;
    reg = Erode(Dilate(reg, w2, h2, k), w2, h2, k);
    reg = Dilate(Erode(reg, w2, h2, k), w2, h2, k);
    FillHoles(reg, w2, h2);
    int cnt = 0, cxs = 0, cys = 0; for (int i = 0; i < reg.Length; i++) if (reg[i]) { cnt++; cxs += i % w2; cys += i / w2; }
    if (cnt < minArea) return null;
    if (filt && (double)cnt / ((bx1 - bx0 + 1) * (by1 - by0 + 1)) < 0.35 && cnt * ps * ps < 25) return null;   // mảng nhỏ méo (đất, rác)
    reg = Largest(reg, w2, h2, cxs / cnt, cys / cnt); if (reg == null) return null;
    List<double[]> ct = Contour(reg, w2, h2); if (ct == null || ct.Count < 8) return null;
    List<double[]> sp = DP(ct, Math.Max(1.5, 0.18 / ps));
    double[] poly = Ortho(sp, reg, w2, h2, ps); if (poly == null) return null;
    for (int i = 0; i < poly.Length; i += 2) { poly[i] += wx0; poly[i + 1] += wy0; }
    return poly;
  }
  static float D(float[] L, float[] A, float[] B, int i, int j) { float a = L[i] - L[j], b = (A[i] - A[j]) * 0.8f, c = (B[i] - B[j]) * 0.8f; return (float)Math.Sqrt(a * a + b * b + c * c); }
  static float[] Box(float[] s, int W, int H, int r) {
    float[] t = new float[W * H], o = new float[W * H];
    for (int y = 0; y < H; y++) { float acc = 0; int n = 0; for (int x = -r; x < W; x++) { if (x + r < W) { acc += s[y * W + x + r]; n++; } if (x - r - 1 >= 0) { acc -= s[y * W + x - r - 1]; n--; } if (x >= 0) t[y * W + x] = acc / n; } }
    for (int x = 0; x < W; x++) { float acc = 0; int n = 0; for (int y = -r; y < H; y++) { if (y + r < H) { acc += t[(y + r) * W + x]; n++; } if (y - r - 1 >= 0) { acc -= t[(y - r - 1) * W + x]; n--; } if (y >= 0) o[y * W + x] = acc / n; } }
    return o;
  }
  static bool[] Grow(float[] L, float[] A, float[] B, float[] G, int W, int H, int cx, int cy, double mL, double mA, double mB, double tol, double gthr, out int area, int maxArea) {
    bool[] reg = new bool[W * H]; int[] q = new int[W * H]; int qh = 0, qt = 0; area = 0;
    int s = cy * W + cx; reg[s] = true; q[qt++] = s; area = 1;
    double sL = mL, sA = mA, sB = mB;
    while (qh < qt) {
      int i = q[qh++]; int x = i % W, y = i / W;
      for (int n = 0; n < 4; n++) {
        int nx = x + (n == 0 ? 1 : n == 1 ? -1 : 0), ny = y + (n == 2 ? 1 : n == 3 ? -1 : 0);
        if (nx < 0 || ny < 0 || nx >= W || ny >= H) continue; int j = ny * W + nx; if (reg[j]) continue;
        double dl = L[j] - mL, da = (A[j] - mA) * 0.8, db = (B[j] - mB) * 0.8;
        if (Math.Sqrt(dl * dl + da * da + db * db) > tol || G[j] > gthr) continue;
        reg[j] = true; q[qt++] = j; area++;
        if (area > maxArea) return reg;
        // trung bình màu cập nhật chậm (mái có bóng nhẹ vẫn đi tiếp, không tràn sang mái khác)
        sL += L[j]; sA += A[j]; sB += B[j];
        if ((area & 255) == 0) { mL = 0.7 * mL + 0.3 * sL / area; mA = 0.7 * mA + 0.3 * sA / area; mB = 0.7 * mB + 0.3 * sB / area; }
      }
    }
    return reg;
  }
  static bool TouchBorder(bool[] r, int W, int H) { for (int x = 0; x < W; x++) if (r[x] || r[(H - 1) * W + x]) return true; for (int y = 0; y < H; y++) if (r[y * W] || r[y * W + W - 1]) return true; return false; }
  static bool[] Dilate(bool[] r, int W, int H, int k) { bool[] t = new bool[W * H], o = new bool[W * H];
    for (int y = 0; y < H; y++) { int last = -100000; for (int x = 0; x < W; x++) { if (r[y * W + x]) last = x; if (x - last <= k) t[y * W + x] = true; } last = 100000; for (int x = W - 1; x >= 0; x--) { if (r[y * W + x]) last = x; if (last - x <= k) t[y * W + x] = true; } }
    for (int x = 0; x < W; x++) { int last = -100000; for (int y = 0; y < H; y++) { if (t[y * W + x]) last = y; if (y - last <= k) o[y * W + x] = true; } last = 100000; for (int y = H - 1; y >= 0; y--) { if (t[y * W + x]) last = y; if (last - y <= k) o[y * W + x] = true; } }
    return o; }
  static bool[] Erode(bool[] r, int W, int H, int k) { bool[] inv = new bool[W * H]; for (int i = 0; i < inv.Length; i++) inv[i] = !r[i]; bool[] d = Dilate(inv, W, H, k); for (int i = 0; i < d.Length; i++) d[i] = !d[i]; return d; }
  static void FillHoles(bool[] r, int W, int H) {
    bool[] bg = new bool[W * H]; int[] q = new int[W * H]; int qh = 0, qt = 0;
    for (int x = 0; x < W; x++) { foreach (int i in new int[] { x, (H - 1) * W + x }) if (!r[i] && !bg[i]) { bg[i] = true; q[qt++] = i; } }
    for (int y = 0; y < H; y++) { foreach (int i in new int[] { y * W, y * W + W - 1 }) if (!r[i] && !bg[i]) { bg[i] = true; q[qt++] = i; } }
    while (qh < qt) { int i = q[qh++]; int x = i % W, y = i / W;
      if (x > 0 && !r[i - 1] && !bg[i - 1]) { bg[i - 1] = true; q[qt++] = i - 1; }
      if (x < W - 1 && !r[i + 1] && !bg[i + 1]) { bg[i + 1] = true; q[qt++] = i + 1; }
      if (y > 0 && !r[i - W] && !bg[i - W]) { bg[i - W] = true; q[qt++] = i - W; }
      if (y < H - 1 && !r[i + W] && !bg[i + W]) { bg[i + W] = true; q[qt++] = i + W; } }
    for (int i = 0; i < r.Length; i++) if (!bg[i]) r[i] = true;
  }
  static bool[] Largest(bool[] r, int W, int H, int cx, int cy) {
    int s = cy * W + cx;
    if (!r[s]) { double best = 1e18; for (int i = 0; i < r.Length; i++) if (r[i]) { double dx = i % W - cx, dy = i / W - cy, dd = dx * dx + dy * dy; if (dd < best) { best = dd; s = i; } } if (best > 1e17) return null; }
    bool[] o = new bool[W * H]; int[] q = new int[W * H]; int qh = 0, qt = 0; o[s] = true; q[qt++] = s;
    while (qh < qt) { int i = q[qh++]; int x = i % W, y = i / W;
      if (x > 0 && r[i - 1] && !o[i - 1]) { o[i - 1] = true; q[qt++] = i - 1; }
      if (x < W - 1 && r[i + 1] && !o[i + 1]) { o[i + 1] = true; q[qt++] = i + 1; }
      if (y > 0 && r[i - W] && !o[i - W]) { o[i - W] = true; q[qt++] = i - W; }
      if (y < H - 1 && r[i + W] && !o[i + W]) { o[i + W] = true; q[qt++] = i + W; } }
    return o;
  }
  // dò viền ngoài (Moore) -> danh sách điểm góc điểm ảnh
  static List<double[]> Contour(bool[] r, int W, int H) {
    int s = -1; for (int i = 0; i < r.Length; i++) if (r[i]) { s = i; break; } if (s < 0) return null;
    Func<int, int, bool> at = (x, y) => x >= 0 && y >= 0 && x < W && y < H && r[y * W + x];
    int[] dx = { 1, 1, 0, -1, -1, -1, 0, 1 }, dy = { 0, 1, 1, 1, 0, -1, -1, -1 };
    List<double[]> pts = new List<double[]>(); int sx = s % W, sy = s / W, cx = sx, cy = sy, dir = 7; int guard = 0;
    do {
      pts.Add(new double[] { cx + 0.5, cy + 0.5 });
      int start = (dir + 6) % 8; bool found = false;
      for (int k = 0; k < 8; k++) { int nd = (start + k) % 8; int nx = cx + dx[nd], ny = cy + dy[nd]; if (at(nx, ny)) { cx = nx; cy = ny; dir = nd; found = true; break; } }
      if (!found) break;
      if (++guard > 4 * W * H) break;
    } while (!(cx == sx && cy == sy));
    return pts;
  }
  static List<double[]> DP(List<double[]> p, double eps) {
    // đa giác khép kín: tách tại 2 điểm xa nhau nhất
    int n = p.Count, a = 0, b = 0; double best = -1;
    for (int i = 0; i < n; i += Math.Max(1, n / 200)) for (int j = i + 1; j < n; j += Math.Max(1, n / 200)) { double dx = p[i][0] - p[j][0], dy = p[i][1] - p[j][1], dd = dx * dx + dy * dy; if (dd > best) { best = dd; a = i; b = j; } }
    List<double[]> r1 = DPo(p, a, b, eps), r2 = DPo(p, b, a + n, eps);
    List<double[]> o = new List<double[]>(r1); o.RemoveAt(o.Count - 1); r2.RemoveAt(r2.Count - 1); o.AddRange(r2); return o;
  }
  static List<double[]> DPo(List<double[]> p, int i0, int i1, double eps) {
    int n = p.Count; double[] A = p[i0 % n], B = p[i1 % n]; double dmax = -1; int idx = -1;
    double vx = B[0] - A[0], vy = B[1] - A[1], len = Math.Sqrt(vx * vx + vy * vy) + 1e-9;
    for (int i = i0 + 1; i < i1; i++) { double[] P = p[i % n]; double dd = Math.Abs((P[0] - A[0]) * vy - (P[1] - A[1]) * vx) / len; if (dd > dmax) { dmax = dd; idx = i; } }
    if (dmax > eps) { List<double[]> l = DPo(p, i0, idx, eps), r = DPo(p, idx, i1, eps); l.RemoveAt(l.Count - 1); l.AddRange(r); return l; }
    return new List<double[]> { A, B };
  }
  // nắn thẳng góc theo hướng chính của đối tượng; gần chữ nhật thì trả hình chữ nhật
  static double[] Ortho(List<double[]> p, bool[] reg, int W, int H, double ps) {
    int n = p.Count; if (n < 3) return null;
    double sc = 0, ss = 0;
    for (int i = 0; i < n; i++) { double[] a = p[i], b = p[(i + 1) % n]; double vx = b[0] - a[0], vy = b[1] - a[1], l = Math.Sqrt(vx * vx + vy * vy); double ang = Math.Atan2(vy, vx); sc += l * Math.Cos(4 * ang); ss += l * Math.Sin(4 * ang); }
    double th = Math.Atan2(ss, sc) / 4, ct = Math.Cos(th), st = Math.Sin(th);
    // hình chữ nhật bao theo hướng chính
    double umin = 1e18, umax = -1e18, vmin = 1e18, vmax = -1e18; int area = 0;
    for (int i = 0; i < reg.Length; i++) if (reg[i]) { double x = i % W + 0.5, y = i / W + 0.5, u = x * ct + y * st, v = -x * st + y * ct; if (u < umin) umin = u; if (u > umax) umax = u; if (v < vmin) vmin = v; if (v > vmax) vmax = v; area++; }
    umin -= 0.5; umax += 0.5; vmin -= 0.5; vmax += 0.5;
    double rect = (umax - umin) * (vmax - vmin);
    if (area / rect > 0.78) {
      double[][] C = { new[] { umin, vmin }, new[] { umax, vmin }, new[] { umax, vmax }, new[] { umin, vmax } };
      double[] o = new double[8]; for (int i = 0; i < 4; i++) { o[2 * i] = C[i][0] * ct - C[i][1] * st; o[2 * i + 1] = C[i][0] * st + C[i][1] * ct; } return o;
    }
    // đa giác: cạnh gần hướng chính / vuông góc thì nắn thẳng, rồi giao các cạnh liên tiếp
    List<double[]> lines = new List<double[]>();   // [px, py, dirx, diry, snapped]
    for (int i = 0; i < n; i++) {
      double[] a = p[i], b = p[(i + 1) % n]; double vx = b[0] - a[0], vy = b[1] - a[1], l = Math.Sqrt(vx * vx + vy * vy); if (l < 1e-6) continue;
      double ang = Math.Atan2(vy, vx) - th; double m = ang - Math.Round(ang / (Math.PI / 2)) * (Math.PI / 2);
      double dirx = vx / l, diry = vy / l, sn = 0;
      if (Math.Abs(m) < 25 * Math.PI / 180) { double na = Math.Atan2(vy, vx) - m; dirx = Math.Cos(na); diry = Math.Sin(na); sn = Math.Round((Math.Atan2(vy, vx) - m - th) / (Math.PI / 2)); sn = ((sn % 4) + 4) % 4 + 1; }
      double mx = (a[0] + b[0]) / 2, my = (a[1] + b[1]) / 2;
      if (lines.Count > 0) { double[] q = lines[lines.Count - 1]; if (sn != 0 && q[4] == sn) { double ql = q[5] + l; q[0] = (q[0] * q[5] + mx * l) / ql; q[1] = (q[1] * q[5] + my * l) / ql; q[5] = ql; continue; } }
      lines.Add(new double[] { mx, my, dirx, diry, sn, l });
    }
    if (lines.Count > 1 && lines[0][4] != 0 && lines[0][4] == lines[lines.Count - 1][4]) { double[] q = lines[lines.Count - 1], f = lines[0]; double ql = q[5] + f[5]; f[0] = (q[0] * q[5] + f[0] * f[5]) / ql; f[1] = (q[1] * q[5] + f[1] * f[5]) / ql; f[5] = ql; lines.RemoveAt(lines.Count - 1); }
    int m2 = lines.Count; if (m2 < 3) return null;
    List<double> outp = new List<double>();
    for (int i = 0; i < m2; i++) {
      double[] a = lines[(i + m2 - 1) % m2], b = lines[i];
      double den = a[2] * b[3] - a[3] * b[2];
      if (Math.Abs(den) < 1e-3) continue;   // song song: bỏ góc
      double t = ((b[0] - a[0]) * b[3] - (b[1] - a[1]) * b[2]) / den;
      outp.Add(a[0] + t * a[2]); outp.Add(a[1] + t * a[3]);
    }
    // gộp đỉnh quá gần nhau (< 0,3 m)
    double mn = 0.3 / ps; List<double> cl = new List<double>();
    for (int i = 0; i < outp.Count; i += 2) { if (cl.Count >= 2) { double dx = outp[i] - cl[cl.Count - 2], dy = outp[i + 1] - cl[cl.Count - 1]; if (dx * dx + dy * dy < mn * mn) continue; } cl.Add(outp[i]); cl.Add(outp[i + 1]); }
    if (cl.Count >= 4) { double dx = cl[0] - cl[cl.Count - 2], dy = cl[1] - cl[cl.Count - 1]; if (dx * dx + dy * dy < mn * mn) { cl.RemoveAt(cl.Count - 1); cl.RemoveAt(cl.Count - 1); } }
    if (cl.Count < 6) return null;
    return cl.ToArray();
  }
}
"@
$IC  = [Globalization.CultureInfo]::InvariantCulture
$URL = 'https://caodoanh3379-jpg.github.io/webgis-flycam/cadtiles/{0}/{1}/{2}.jpg'
$CACHE = Join-Path $env:LOCALAPPDATA 'FlycamBT\cache'
$RES = Join-Path $OutDir '_ketqua.txt'
if ($ResFile) { $RES = $ResFile; [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($RES)) | Out-Null }
$API = 'https://script.google.com/macros/s/AKfycbwwl1Icdkm50jpx8Q362H_VwTorak88InxSXBseoAQQ5nVgfvocGGO9MeITEW2ebaUx/exec'
$ACCF = Join-Path $env:LOCALAPPDATA 'FlycamBT\acc.dat'   # tài khoản đã đăng nhập (mật khẩu mã hóa DPAPI, chỉ máy/người dùng này giải được)

# ---------------- đăng nhập: chỉ tài khoản vai trò "cad" (hoặc admin) trong sheet TaiKhoan ----------------
function Test-FLAcc([string]$accN, [string]$accK) {
  $body = '{"act":"fl","u":' + (ConvertTo-Json $accN) + ',"p":' + (ConvertTo-Json $accK) + '}'
  $wc = New-Object Net.WebClient; $wc.Encoding = [Text.Encoding]::UTF8; $wc.Headers['Content-Type'] = 'text/plain; charset=utf-8'
  $txt = $wc.UploadString($API, 'POST', $body); $wc.Dispose()
  $m = [regex]::Match($txt, '\{[^{}]*"ok"[^{}]*\}')
  if (-not $m.Success) { throw 'May chu tra loi khong hop le' }
  return ($m.Value | ConvertFrom-Json)
}
function Plain($sec) { $b = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($sec); try { return [Runtime.InteropServices.Marshal]::PtrToStringAuto($b) } finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($b) } }
function Login-FL {
  $accN = $null; $accK = $null; $fresh = $false
  if (Test-Path $ACCF) { try { $L = @(Get-Content $ACCF); $accN = $L[0]; $accK = Plain (ConvertTo-SecureString $L[1]) } catch { $accN = $null; $accK = $null } }
  for ($t = 0; $t -lt 3; $t++) {
    if (-not $accN -or -not $accK) {
      Write-Host ''; Write-Host '===== DANG NHAP LENH FL (tai khoan do Ban QLDA cap) =====' -ForegroundColor Yellow
      $accN = Read-Host 'Ten dang nhap'; $accK = Plain (Read-Host 'Mat khau' -AsSecureString); $fresh = $true
    }
    $r = $null
    try { $r = Test-FLAcc $accN $accK } catch { throw ('Khong ket noi duoc may chu kiem tra tai khoan (can Internet): ' + $_.Exception.Message) }
    if ($r.ok) {
      if ($fresh) { [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($ACCF)) | Out-Null; Set-Content -Path $ACCF -Value @($accN, (ConvertFrom-SecureString (ConvertTo-SecureString $accK -AsPlainText -Force))) }
      Write-Host ('Da dang nhap: ' + $r.ten) -ForegroundColor Green; return
    }
    Write-Host ('Khong dang nhap duoc: ' + $r.msg) -ForegroundColor Red
    if (Test-Path $ACCF) { Remove-Item $ACCF -Force }
    $accN = $null; $accK = $null
  }
  throw 'Chua dang nhap duoc tai khoan FL - khong tai anh.'
}
# AutoCAD bản cũ làm hỏng tên thư mục có dấu (vd "Ph\U+01B0\U+1EDDng B?nh T?n"): giải mã \U+XXXX, ký tự "?" dò theo thư mục thật
function Resolve-Dir([string]$d) {
  $d = $d.TrimEnd('\')
  if (Test-Path -LiteralPath $d) { return $d }
  $x = [regex]::Replace($d, '\\U\+([0-9A-Fa-f]{4})', { param($m) [string][char][Convert]::ToInt32($m.Groups[1].Value, 16) })
  if (Test-Path -LiteralPath $x) { return $x }
  $w = [regex]::Replace([Management.Automation.WildcardPattern]::Escape($x).Replace('`?', '?'), '[^\x00-\x7F]', '?')
  $hit = @(Get-Item -Path $w -ErrorAction SilentlyContinue | Where-Object { $_.PSIsContainer })
  if ($hit.Count -ge 1) { return $hit[0].FullName }
  throw ('Khong tim thay thu muc ban ve: ' + $d)
}
function Resolve-File([string]$f, [string]$dwgDir) {
  if ($f -and (Test-Path -LiteralPath $f)) { return $f }
  $x = [regex]::Replace($f, '\\U\+([0-9A-Fa-f]{4})', { param($m) [string][char][Convert]::ToInt32($m.Groups[1].Value, 16) })
  if (Test-Path -LiteralPath $x) { return $x }
  $w = [regex]::Replace([Management.Automation.WildcardPattern]::Escape($x).Replace('`?', '?'), '[^\x00-\x7F]', '?')
  $hit = @(Get-Item -Path $w -ErrorAction SilentlyContinue); if ($hit.Count) { return $hit[0].FullName }
  if ($dwgDir) { try { $dd = Resolve-Dir $dwgDir; $leaf = Split-Path $x -Leaf; $p2 = Join-Path $dd $leaf; if (Test-Path -LiteralPath $p2) { return $p2 } } catch {} }
  return $null
}
# ---------------- FLVE: dò mép mái nhà / mộ quanh các điểm bấm, trả polyline VN-2000 ----------------
function Do-Trace {
  $L = @(Get-Content -LiteralPath $ReqFile -Encoding Default)
  $dwg = ''; $imgs = @{}; $pts = @(); $out = @(); $win = $null
  foreach ($ln in $L) {
    $f = $ln.Split(';')
    if ($f[0] -eq 'DIR') { $dwg = $f[1] }
    elseif ($f[0] -eq 'IMG') { $imgs[$f[1]] = $f }
    elseif ($f[0] -eq 'PT') { $pts += ,$f }
    elseif ($f[0] -eq 'WIN') { $win = $f }
  }
  $cache = @{}; $cnt = 0
  function Get-Bmp($key) {
    if (-not $cache.ContainsKey($key)) {
      $fp = Resolve-File $imgs[$key][2] $dwg
      if (-not $fp) { Write-Host ('  khong tim thay file anh: ' + $imgs[$key][2]); $cache[$key] = $null }
      else { $src = [System.Drawing.Image]::FromFile($fp); $bm = New-Object System.Drawing.Bitmap($src.Width, $src.Height, [System.Drawing.Imaging.PixelFormat]::Format24bppRgb)
             $gg = [System.Drawing.Graphics]::FromImage($bm); $gg.DrawImage($src, 0, 0, $src.Width, $src.Height); $gg.Dispose(); $src.Dispose(); $cache[$key] = $bm }
    }
    return $cache[$key]
  }
  if ($win) {   # quét cả khung: vẽ mọi đối tượng trong khung, trên từng ảnh flycam giao với khung
    $wE = @([double]::Parse($win[1], $IC), [double]::Parse($win[3], $IC)); $wN = @([double]::Parse($win[2], $IC), [double]::Parse($win[4], $IC))
    foreach ($key in $imgs.Keys) {
      $im = $imgs[$key]; $bm = Get-Bmp $key; if (-not $bm) { continue }
      $E0 = [double]::Parse($im[3], $IC); $N0 = [double]::Parse($im[4], $IC); $Wm = [double]::Parse($im[5], $IC); $Hm = [double]::Parse($im[6], $IC); $ro = [double]::Parse($im[7], $IC)
      $iw = $bm.Width; $ih = $bm.Height; $cs = [Math]::Cos($ro); $sn = [Math]::Sin($ro); $xs = @(); $ys = @()
      foreach ($ce in $wE) { foreach ($cn in $wN) { $du = ($ce - $E0) * $cs + ($cn - $N0) * $sn; $dv = -($ce - $E0) * $sn + ($cn - $N0) * $cs; $xs += $du / $Wm * $iw; $ys += $ih - $dv / $Hm * $ih } }
      $qx0 = [int][Math]::Floor(($xs | Measure-Object -Minimum).Minimum); $qx1 = [int][Math]::Ceiling(($xs | Measure-Object -Maximum).Maximum)
      $qy0 = [int][Math]::Floor(($ys | Measure-Object -Minimum).Minimum); $qy1 = [int][Math]::Ceiling(($ys | Measure-Object -Maximum).Maximum)
      if ($qx1 -le 0 -or $qy1 -le 0 -or $qx0 -ge $iw -or $qy0 -ge $ih) { continue }
      Write-Host ('Dang quet anh ' + $key + ' (' + ($qx1 - $qx0) + ' x ' + ($qy1 - $qy0) + ' diem anh)...')
      $polys = [FcTrace]::TraceAll($bm, $qx0, $qy0, $qx1, $qy1, $Wm / $iw)
      foreach ($poly in $polys) {
        $s = 'PL'
        for ($k = 0; $k -lt $poly.Length; $k += 2) { $uu = $poly[$k] / $iw * $Wm; $vv = ($ih - $poly[$k + 1]) / $ih * $Hm; $s += ';' + (F ($E0 + $uu * $cs - $vv * $sn)) + ',' + (F ($N0 + $uu * $sn + $vv * $cs)) }
        $out += $s
      }
      Write-Host ('  ' + $polys.Count + ' doi tuong')
    }
  }
  foreach ($pt in $pts) {
    $cnt++; $im = $imgs[$pt[1]]; $E = [double]::Parse($pt[2], $IC); $N = [double]::Parse($pt[3], $IC)
    Write-Host ('Dang do diem {0}/{1}...' -f $cnt, $pts.Count)
    $bm = Get-Bmp $pt[1]; if (-not $bm) { $out += ('NO;' + $pt[2] + ';' + $pt[3]); continue }
    $E0 = [double]::Parse($im[3], $IC); $N0 = [double]::Parse($im[4], $IC); $Wm = [double]::Parse($im[5], $IC); $Hm = [double]::Parse($im[6], $IC); $ro = [double]::Parse($im[7], $IC)
    $iw = $bm.Width; $ih = $bm.Height; $cs = [Math]::Cos($ro); $sn = [Math]::Sin($ro)
    $du = ($E - $E0) * $cs + ($N - $N0) * $sn; $dv = -($E - $E0) * $sn + ($N - $N0) * $cs
    $px = [int]($du / $Wm * $iw); $py = [int]($ih - $dv / $Hm * $ih)
    $poly = $null; try { $poly = [FcTrace]::Trace($bm, $px, $py, $Wm / $iw) } catch { Write-Host ('  loi: ' + $_.Exception.Message) }
    if (-not $poly) { $out += ('NO;' + $pt[2] + ';' + $pt[3]); continue }
    $s = 'PL'
    for ($k = 0; $k -lt $poly.Length; $k += 2) {
      $uu = $poly[$k] / $iw * $Wm; $vv = ($ih - $poly[$k + 1]) / $ih * $Hm
      $s += ';' + (F ($E0 + $uu * $cs - $vv * $sn)) + ',' + (F ($N0 + $uu * $sn + $vv * $cs))
    }
    $out += $s
  }
  foreach ($b in $cache.Values) { if ($b) { $b.Dispose() } }
  if (-not $out.Count) { $out = @('LOI;Khong do duoc doi tuong nao') }
  Set-Content -Path $RES -Value $out -Encoding ASCII
  Write-Host 'Xong. Dang ve vao AutoCAD...'
}

# ---------------- VN-2000 <-> WGS84 (giống hệt proj4 trên web) ----------------
$PI = [Math]::PI
$a = 6378137.0; $f = 1 / 298.257223563; $es2 = $f * (2 - $f); $eps2 = $es2 / (1 - $es2)
$k0 = 0.9999; $L0 = 105.75 * $PI / 180; $FE = 500000.0
$HP = @(-191.90441429, -39.30318279, -111.45032835, -0.00928836, 0.01975479, -0.00427372, 0.252906278)
$AS = $PI / 180 / 3600

function G2E([double]$lat, [double]$lon) {
  $s = [Math]::Sin($lat); $N = $a / [Math]::Sqrt(1 - $es2 * $s * $s)
  return @(($N * [Math]::Cos($lat) * [Math]::Cos($lon)), ($N * [Math]::Cos($lat) * [Math]::Sin($lon)), ($N * (1 - $es2) * $s))
}
function E2G([double]$X, [double]$Y, [double]$Zc) {
  $lon = [Math]::Atan2($Y, $X); $p = [Math]::Sqrt($X * $X + $Y * $Y); $lat = [Math]::Atan2($Zc, $p * (1 - $es2))
  for ($i = 0; $i -lt 6; $i++) { $s = [Math]::Sin($lat); $N = $a / [Math]::Sqrt(1 - $es2 * $s * $s); $lat = [Math]::Atan2($Zc + $es2 * $N * $s, $p) }
  return @($lat, $lon)
}
function Helm([double]$X, [double]$Y, [double]$Zc, [double]$sg) {
  $dx = $HP[0] * $sg; $dy = $HP[1] * $sg; $dz = $HP[2] * $sg
  $rx = $HP[3] * $sg * $AS; $ry = $HP[4] * $sg * $AS; $rz = $HP[5] * $sg * $AS; $s = 1 + $HP[6] * $sg * 1e-6
  return @(($dx + $s * ($X - $rz * $Y + $ry * $Zc)), ($dy + $s * ($rz * $X + $Y - $rx * $Zc)), ($dz + $s * (-$ry * $X + $rx * $Y + $Zc)))
}
function MArc([double]$lat) {
  $e4 = $es2 * $es2; $e6 = $e4 * $es2
  return $a * ((1 - $es2 / 4 - 3 * $e4 / 64 - 5 * $e6 / 256) * $lat - (3 * $es2 / 8 + 3 * $e4 / 32 + 45 * $e6 / 1024) * [Math]::Sin(2 * $lat) + (15 * $e4 / 256 + 45 * $e6 / 1024) * [Math]::Sin(4 * $lat) - (35 * $e6 / 3072) * [Math]::Sin(6 * $lat))
}
function TMF([double]$lat, [double]$lon) {
  $sn = [Math]::Sin($lat); $cs = [Math]::Cos($lat); $tn = [Math]::Tan($lat)
  $nu = $a / [Math]::Sqrt(1 - $es2 * $sn * $sn); $tt = $tn * $tn; $cc = $eps2 * $cs * $cs; $q = ($lon - $L0) * $cs
  $q2 = $q * $q; $q3 = $q2 * $q; $q4 = $q3 * $q; $q5 = $q4 * $q; $q6 = $q5 * $q
  $east = $FE + $k0 * $nu * ($q + (1 - $tt + $cc) * $q3 / 6 + (5 - 18 * $tt + $tt * $tt + 72 * $cc - 58 * $eps2) * $q5 / 120)
  $north = $k0 * ((MArc $lat) + $nu * $tn * ($q2 / 2 + (5 - $tt + 9 * $cc + 4 * $cc * $cc) * $q4 / 24 + (61 - 58 * $tt + $tt * $tt + 600 * $cc - 330 * $eps2) * $q6 / 720))
  return @($east, $north)
}
function TMI([double]$east, [double]$north) {
  $e4 = $es2 * $es2; $e6 = $e4 * $es2
  $mu = ($north / $k0) / ($a * (1 - $es2 / 4 - 3 * $e4 / 64 - 5 * $e6 / 256))
  $ee = (1 - [Math]::Sqrt(1 - $es2)) / (1 + [Math]::Sqrt(1 - $es2))
  $ph = $mu + (3 * $ee / 2 - 27 * [Math]::Pow($ee, 3) / 32) * [Math]::Sin(2 * $mu) + (21 * $ee * $ee / 16 - 55 * [Math]::Pow($ee, 4) / 32) * [Math]::Sin(4 * $mu) + (151 * [Math]::Pow($ee, 3) / 96) * [Math]::Sin(6 * $mu) + (1097 * [Math]::Pow($ee, 4) / 512) * [Math]::Sin(8 * $mu)
  $sn = [Math]::Sin($ph); $tn = [Math]::Tan($ph)
  $n1 = $a / [Math]::Sqrt(1 - $es2 * $sn * $sn); $t1 = $tn * $tn; $c1 = $eps2 * [Math]::Cos($ph) * [Math]::Cos($ph)
  $r1 = $a * (1 - $es2) / [Math]::Pow(1 - $es2 * $sn * $sn, 1.5); $dd = ($east - $FE) / ($n1 * $k0)
  $d2 = $dd * $dd; $d3 = $d2 * $dd; $d4 = $d3 * $dd; $d5 = $d4 * $dd; $d6 = $d5 * $dd
  $lat = $ph - ($n1 * $tn / $r1) * ($d2 / 2 - (5 + 3 * $t1 + 10 * $c1 - 4 * $c1 * $c1 - 9 * $eps2) * $d4 / 24 + (61 + 90 * $t1 + 298 * $c1 + 45 * $t1 * $t1 - 252 * $eps2 - 3 * $c1 * $c1) * $d6 / 720)
  $lon = $L0 + ($dd - (1 + 2 * $t1 + $c1) * $d3 / 6 + (5 - 2 * $c1 + 28 * $t1 - 3 * $c1 * $c1 + 8 * $eps2 + 24 * $t1 * $t1) * $d5 / 120) / [Math]::Cos($ph)
  return @($lat, $lon)
}
function VN2WGS([double]$E, [double]$Nn) {   # -> lon, lat (độ)
  $g = TMI $E $Nn; $x = G2E $g[0] $g[1]; $w = Helm $x[0] $x[1] $x[2] 1; $r = E2G $w[0] $w[1] $w[2]
  return @(($r[1] * 180 / $PI), ($r[0] * 180 / $PI))
}
function WGS2VN([double]$lon, [double]$lat) {   # -> E (Y VN), N (X VN)
  $x = G2E ($lat * $PI / 180) ($lon * $PI / 180); $v = Helm $x[0] $x[1] $x[2] -1; $g = E2G $v[0] $v[1] $v[2]
  return TMF $g[0] $g[1]
}
$NPX = [Math]::Pow(2, $Z) * 256
function LL2P([double]$lon, [double]$lat) { $r = $lat * $PI / 180; return @((($lon + 180) / 360 * $NPX), ((1 - [Math]::Log([Math]::Tan($r) + 1 / [Math]::Cos($r)) / $PI) / 2 * $NPX)) }
function P2LL([double]$x, [double]$y) { return @(($x / $NPX * 360 - 180), ([Math]::Atan([Math]::Sinh($PI * (1 - 2 * $y / $NPX))) * 180 / $PI)) }
function P2VN([double]$x, [double]$y) { $l = P2LL $x $y; return WGS2VN $l[0] $l[1] }
function F([double]$v) { return $v.ToString('0.0000', $IC) }

# ---------------- tải ô ảnh (song song, có bộ nhớ đệm 7 ngày) ----------------
function Get-Tiles($list) {
  $fail = 0; $B = 1000; $doneAll = 0
  for ($i = 0; $i -lt $list.Count; $i += $B) {
    $j = [Math]::Min($i + $B - 1, $list.Count - 1); $part = @($list[$i..$j]); $tasks = New-Object 'System.Collections.Generic.List[System.Threading.Tasks.Task]'; $wcs = @()
    foreach ($t in $part) {
      [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($t.p)) | Out-Null
      $wc = New-Object Net.WebClient; $wcs += $wc; $tasks.Add($wc.DownloadFileTaskAsync($t.u, $t.p + '.part'))
    }
    $arr = $tasks.ToArray()
    while ($true) {   # chờ, báo tiến độ mỗi 0,5 giây
      $n = @($arr | Where-Object { $_.IsCompleted }).Count
      Write-Host ("`r  da tai {0}/{1} o anh   " -f ($doneAll + $n), $list.Count) -NoNewline
      if ($n -ge $arr.Count) { break }
      Start-Sleep -Milliseconds 500
    }
    for ($k = 0; $k -lt $part.Count; $k++) {
      $p = $part[$k].p
      if ($arr[$k].Status -eq 'RanToCompletion') { Move-Item -Force ($p + '.part') $p; if (Test-Path ($p + '.none')) { Remove-Item ($p + '.none') } }
      else {
        if (Test-Path ($p + '.part')) { Remove-Item ($p + '.part') }
        $ex = $arr[$k].Exception; $we = $null; if ($ex) { $we = $ex.InnerException }
        if ($we -is [Net.WebException] -and $we.Response -and [int]$we.Response.StatusCode -eq 404) { Set-Content -Path ($p + '.none') -Value '' }
        else { $fail++ }
      }
      $wcs[$k].Dispose()
    }
    $doneAll += $part.Count
  }
  Write-Host ''
  return $fail
}

try {
  $OutDir = Resolve-Dir $OutDir
  $TMP = Join-Path $OutDir '_flycam_tmp'   # ảnh làm dở để ở đây; chỉ chuyển ra khi xong hết (đóng cửa sổ giữa chừng = hủy toàn bộ)
  Write-Host ('Luu anh vao: ' + $OutDir)
  if (Test-Path $RES) { Remove-Item $RES }
  Login-FL
  if ($Mode -eq 've') { Do-Trace; return }
  if (Test-Path -LiteralPath $TMP) { Remove-Item -LiteralPath $TMP -Recurse -Force }
  [IO.Directory]::CreateDirectory($TMP) | Out-Null
  Write-Host 'Muon HUY: dong cua so nay (nut X) - se khong chen anh nao vao ban ve.'
  if (Test-Path $RES) { Remove-Item $RES }
  $eMin = [Math]::Min($E1, $E2); $eMax = [Math]::Max($E1, $E2); $nMin = [Math]::Min($N1, $N2); $nMax = [Math]::Max($N1, $N2)
  if ($nMin -lt 1000000 -or $nMin -gt 1400000 -or $eMin -lt 400000 -or $eMin -gt 800000) { throw 'Toa do khong phai VN-2000 (X ~ 590000, Y ~ 1190000). Kiem tra lai ban ve.' }
  Write-Host ('Vung chon: {0} x {1} m' -f [Math]::Round($eMax - $eMin), [Math]::Round($nMax - $nMin))
  $xs = @(); $ys = @()
  foreach ($c in @(@($eMin, $nMin), @($eMax, $nMin), @($eMin, $nMax), @($eMax, $nMax))) { $l = VN2WGS $c[0] $c[1]; $p = LL2P $l[0] $l[1]; $xs += $p[0]; $ys += $p[1] }
  $px0 = [Math]::Floor(($xs | Measure-Object -Minimum).Minimum); $px1 = [Math]::Ceiling(($xs | Measure-Object -Maximum).Maximum)
  $py0 = [Math]::Floor(($ys | Measure-Object -Minimum).Minimum); $py1 = [Math]::Ceiling(($ys | Measure-Object -Maximum).Maximum)
  if (($px1 - $px0) * ($py1 - $py0) -gt 600e6) { throw 'Vung chon qua lon (> ~3 km x 3 km). Hay chon nho hon.' }
  $CH = [int](4096 / [Math]::Max(1, $U)); $out = @(); $idx = 0
  $stamp = (Get-Date).ToString('yyyyMMdd_HHmmss')
  for ($cy = $py0; $cy -lt $py1; $cy += $CH) {
    for ($cx = $px0; $cx -lt $px1; $cx += $CH) {
      $w = [int][Math]::Min($CH, $px1 - $cx); $h = [int][Math]::Min($CH, $py1 - $cy)
      $tx0 = [int][Math]::Floor($cx / 256); $tx1 = [int][Math]::Floor(($cx + $w - 1) / 256)
      $ty0 = [int][Math]::Floor($cy / 256); $ty1 = [int][Math]::Floor(($cy + $h - 1) / 256)
      $need = @(); $old = (Get-Date).AddDays(-7)
      for ($tx = $tx0; $tx -le $tx1; $tx++) { for ($ty = $ty0; $ty -le $ty1; $ty++) {
        $p = Join-Path $CACHE ("$Z\$tx\$ty.jpg")
        $ok = (Test-Path $p) -and ((Get-Item $p).LastWriteTime -gt $old)
        $no = (Test-Path ($p + '.none')) -and ((Get-Item ($p + '.none')).LastWriteTime -gt $old)
        if (-not $ok -and -not $no) { $need += [pscustomobject]@{ u = ($URL -f $Z, $tx, $ty); p = $p } }
      } }
      $idx++
      Write-Host ('Khoi anh {0}: {1} o can tai' -f $idx, $need.Count)
      $fail = 0; if ($need.Count) { $fail = Get-Tiles $need }
      if ($fail) { Write-Host ('  CANH BAO: {0} o anh tai loi (mang?) - chay lai lenh de bo sung' -f $fail) }
      $bmp = New-Object System.Drawing.Bitmap($w, $h, [System.Drawing.Imaging.PixelFormat]::Format24bppRgb)
      $g = [System.Drawing.Graphics]::FromImage($bmp); $g.Clear([System.Drawing.Color]::White); $any = $false
      for ($tx = $tx0; $tx -le $tx1; $tx++) { for ($ty = $ty0; $ty -le $ty1; $ty++) {
        $p = Join-Path $CACHE ("$Z\$tx\$ty.jpg")
        if (Test-Path $p) {
          try { $img = [System.Drawing.Image]::FromFile($p); $g.DrawImage($img, [int]($tx * 256 - $cx), [int]($ty * 256 - $cy), 256, 256); $img.Dispose(); $any = $true } catch {}
        }
      } }
      $g.Dispose()
      if (-not $any) { $bmp.Dispose(); Write-Host '  (khong co anh flycam o khoi nay)'; continue }
      $LL = P2VN $cx ($cy + $h); $LR = P2VN ($cx + $w) ($cy + $h); $UL = P2VN $cx $cy
      $wid = [Math]::Sqrt([Math]::Pow($LR[0] - $LL[0], 2) + [Math]::Pow($LR[1] - $LL[1], 2))
      $hei = [Math]::Sqrt([Math]::Pow($UL[0] - $LL[0], 2) + [Math]::Pow($UL[1] - $LL[1], 2))
      $rot = [Math]::Atan2($LR[1] - $LL[1], $LR[0] - $LL[0])
      # Web Mercator kéo giãn chiều Bắc-Nam ~0,65% so với mặt đất: nắn lại để điểm ảnh vuông đúng thực địa,
      # đồng thời phóng ảnh lên $U lần (bicubic chất lượng cao) rồi làm sắc nét để zoom gần trong CAD đỡ mờ
      $w2 = $w * $U; $h2 = [int][Math]::Round($hei / ($wid / $w) * $U)
      $b2 = New-Object System.Drawing.Bitmap($w2, $h2, [System.Drawing.Imaging.PixelFormat]::Format24bppRgb)
      $g2 = [System.Drawing.Graphics]::FromImage($b2)
      $g2.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
      $g2.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
      $ia = New-Object System.Drawing.Imaging.ImageAttributes; $ia.SetWrapMode([System.Drawing.Drawing2D.WrapMode]::TileFlipXY)
      $g2.DrawImage($bmp, (New-Object System.Drawing.Rectangle(0, 0, $w2, $h2)), 0, 0, $w, $h, [System.Drawing.GraphicsUnit]::Pixel, $ia)
      $g2.Dispose(); $ia.Dispose(); $bmp.Dispose(); $bmp = $b2
      if ($U -gt 1) { try { [FcSharp]::Unsharp($bmp, 1.8, 2); [FcSharp]::Unsharp($bmp, 0.6, 6) } catch { Write-Host ('  (bo qua lam net: ' + $_.Exception.Message + ')') } }
      $name = "Flycam_VN2000_{0}_{1}.jpg" -f $stamp, $idx
      $enc = [System.Drawing.Imaging.ImageCodecInfo]::GetImageEncoders() | Where-Object { $_.MimeType -eq 'image/jpeg' }
      $ep = New-Object System.Drawing.Imaging.EncoderParameters(1)
      $ep.Param[0] = New-Object System.Drawing.Imaging.EncoderParameter([System.Drawing.Imaging.Encoder]::Quality, [long]92)
      $bmp.Save((Join-Path $TMP $name), $enc, $ep); $bmp.Dispose()
      $out += ($name + ';' + (F $LL[0]) + ';' + (F $LL[1]) + ';' + (F $wid) + ';' + (F $hei) + ';' + $rot.ToString('0.0000000000', $IC))
    }
  }
  if (-not $out.Count) { throw 'Vung chon khong co anh flycam (ngoai pham vi phuong Binh Tan?).' }
  foreach ($ln in $out) { $nm = $ln.Split(';')[0]; Move-Item -Force -LiteralPath (Join-Path $TMP $nm) -Destination (Join-Path $OutDir $nm) }
  Remove-Item -LiteralPath $TMP -Recurse -Force
  Set-Content -Path $RES -Value $out -Encoding ASCII
  Write-Host ('Xong: {0} anh. Dang chen vao AutoCAD...' -f $out.Count)
} catch {
  if ($TMP -and (Test-Path -LiteralPath $TMP)) { Remove-Item -LiteralPath $TMP -Recurse -Force -ErrorAction SilentlyContinue }
  Set-Content -Path $RES -Value ('LOI;' + $_.Exception.Message) -Encoding ASCII
  Write-Host ('LOI: ' + $_.Exception.Message); Start-Sleep -Seconds 4
}
