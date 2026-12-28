# Flycam Phường Bình Tân -> ảnh chèn AutoCAD đúng tọa độ VN-2000 (KTT 105°45', múi 3°)
# Được gọi từ lệnh FLYCAM (flycam_vn2000.lsp). Chạy được trên mọi máy Windows 10/11 (PowerShell 5.1 có sẵn).
param([double]$E1, [double]$N1, [double]$E2, [double]$N2, [string]$OutDir, [int]$Z = 20, [int]$U = 2, [string]$ResFile = '')
$ErrorActionPreference = 'Stop'
try { $Host.UI.RawUI.WindowTitle = 'FL - Flycam VN-2000 - dang tai anh' } catch {}
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
[Net.ServicePointManager]::DefaultConnectionLimit = 200   # mặc định Windows chỉ 2 kết nối/máy chủ -> tải song song 200 ô
[Net.ServicePointManager]::Expect100Continue = $false
Add-Type -AssemblyName System.Drawing
# Làm sắc nét (unsharp mask) nhanh bằng C#: giúp ảnh phóng to trong CAD rõ cạnh nhà, mép đường
Add-Type -ReferencedAssemblies ([System.Drawing.Bitmap].Assembly.Location) -TypeDefinition @"
using System; using System.Drawing; using System.Drawing.Imaging; using System.Runtime.InteropServices;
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
  $w = [Management.Automation.WildcardPattern]::Escape($x).Replace('`?', '?')
  $hit = @(Get-Item -Path $w -ErrorAction SilentlyContinue | Where-Object { $_.PSIsContainer })
  if ($hit.Count -ge 1) { return $hit[0].FullName }
  throw ('Khong tim thay thu muc ban ve: ' + $d)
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
