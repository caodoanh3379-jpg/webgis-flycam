using System; using System.Collections.Generic; using System.Drawing; using System.Drawing.Imaging; using System.Runtime.InteropServices;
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
