;;; ==========================================================================
;;;  FLYCAM VN-2000  -  Chen anh flycam Phuong Binh Tan vao AutoCAD dung toa do
;;;  Lenh: FL   (quet 2 goc vung can lay anh, ban ve dang o he VN-2000, don vi met)
;;;  He toa do: VN-2000, KTT 105d45', mui 3 do  (X ban ve = Dong/Y, Y ban ve = Bac/X)
;;;  Can: Windows 10/11 + Internet. Anh lay tu ban do flycam moi nhat tren web (zoom 20).
;;; ==========================================================================
(vl-load-com)

(setq *FC-PS-URL* "https://caodoanh3379-jpg.github.io/webgis-flycam/cad/flycam_vn2000.ps1")
(setq *FC-LSP-DIR* (if (findfile "flycam_vn2000.lsp") (vl-filename-directory (findfile "flycam_vn2000.lsp"))))

(defun fc:ascii-p (s) (vl-every '(lambda (c) (< c 128)) (vl-string->list s)))

(defun fc:split (s d / p r)
  (while (setq p (vl-string-search d s))
    (setq r (cons (substr s 1 p) r) s (substr s (+ p 1 (strlen d)))))
  (reverse (cons s r)))

(defun fc:mkdirs (path / parts cur)
  (setq parts (fc:split (vl-string-right-trim "\\" path) "\\") cur (car parts))
  (foreach p (cdr parts) (setq cur (strcat cur "\\" p)) (if (not (vl-file-directory-p cur)) (vl-mkdir cur)))
  (vl-file-directory-p path))

;; Tim ban script du phong tren may (khi mat mang)
(defun fc:local-ps ( / c)
  (vl-some '(lambda (c) (if (and c (findfile c)) c))
    (list (if *FC-LSP-DIR* (strcat *FC-LSP-DIR* "\\flycam_vn2000.ps1"))
          (strcat (getenv "USERPROFILE") "\\Downloads\\FLYCAM\\flycam_vn2000.ps1")
          (strcat (getvar "DWGPREFIX") "flycam_vn2000.ps1")
          (findfile "flycam_vn2000.ps1"))))

;; Cat da giac (Sutherland-Hodgman) theo khung chu nhat xmin ymin xmax ymax
(defun fc:clip-edge (pts inside isect / out prev cur)
  (setq prev (last pts) out nil)
  (foreach cur pts
    (cond ((apply inside (list cur))
           (if (not (apply inside (list prev))) (setq out (cons (apply isect (list prev cur)) out)))
           (setq out (cons cur out)))
          ((apply inside (list prev)) (setq out (cons (apply isect (list prev cur)) out))))
    (setq prev cur))
  (reverse out))
(defun fc:ix (a b x) (list x (+ (cadr a) (* (- (cadr b) (cadr a)) (/ (- x (car a)) (- (car b) (car a)))))))
(defun fc:iy (a b y) (list (+ (car a) (* (- (car b) (car a)) (/ (- y (cadr a)) (- (cadr b) (cadr a))))) y))
(defun fc:clip-rect (pts x0 y0 x1 y1)
  (if pts (setq pts (fc:clip-edge pts (function (lambda (p) (>= (car p) x0))) (function (lambda (a b) (fc:ix a b x0))))))
  (if pts (setq pts (fc:clip-edge pts (function (lambda (p) (<= (car p) x1))) (function (lambda (a b) (fc:ix a b x1))))))
  (if pts (setq pts (fc:clip-edge pts (function (lambda (p) (>= (cadr p) y0))) (function (lambda (a b) (fc:iy a b y0))))))
  (if pts (setq pts (fc:clip-edge pts (function (lambda (p) (<= (cadr p) y1))) (function (lambda (a b) (fc:iy a b y1))))))
  pts)
;; Cat anh theo dung khung da quet (anh chi hien trong khung)
(defun fc:clip-image (obj e0 n0 w h r x0 y0 x1 y1 / c s ux uy vx vy ll lr ur ul poly arr)
  (setq c (cos r) s (sin r) ux (* w c) uy (* w s) vx (* h (- s)) vy (* h c)
        ll (list e0 n0) lr (list (+ e0 ux) (+ n0 uy)) ur (list (+ e0 ux vx) (+ n0 uy vy)) ul (list (+ e0 vx) (+ n0 vy)))
  (setq poly (fc:clip-rect (list ll lr ur ul) x0 y0 x1 y1))
  (if (>= (length poly) 3)
    (progn
      (setq poly (append poly (list (car poly))))
      (setq arr (vlax-make-safearray vlax-vbDouble (cons 0 (1- (* 2 (length poly))))))
      (vlax-safearray-fill arr (apply 'append (mapcar '(lambda (p) (list (car p) (cadr p))) poly)))
      (vla-ClipBoundary obj (vlax-make-variant arr))
      (vla-put-ClippingEnabled obj :vlax-true))))

;; Huy: xoa anh lam do trong thu muc _tmp
;; Huy: xoa thu muc anh lam do (_tmp) - dung FileSystemObject cho ca duong dan co dau
(defun fc:clean-tmp (dir) (vl-catch-all-apply 'fc:rmdir (list (strcat dir "\\_flycam_tmp"))))
(defun fc:rmdir (d / fso) (setq fso (vlax-create-object "Scripting.FileSystemObject")) (vlax-invoke-method fso 'DeleteFolder d :vlax-true) (vlax-release-object fso))

(defun c:FL ( / p1 p2 dir ps res cmd sh f line parts doc ms obj n lay ss err old)
  (setq p1 (getpoint "\nFL - Chon goc thu nhat vung lay anh (toa do VN-2000): "))
  (if p1 (setq p2 (getcorner p1 "\nChon goc doi dien: ")))
  (if p1 (setq p1 (trans p1 1 0)))
  (if p2 (setq p2 (trans p2 1 0)))
  (cond
    ((not (and p1 p2)) (princ "\nDa huy."))
    ((or (< (min (car p1) (car p2)) 400000) (> (max (car p1) (car p2)) 800000)
         (< (min (cadr p1) (cadr p2)) 1000000) (> (max (cadr p1) (cadr p2)) 1400000))
     (princ "\nToa do khong phai VN-2000 (X ~ 590000, Y ~ 1190000). Kiem tra lai ban ve / UCS (dung UCS World)."))
    (t
     ;; anh luu NGAY CANH file DWG: may khac mo ban ve, AutoCAD tu tim anh trong thu muc cua ban ve
     (if (= (getvar "DWGTITLED") 0)
       (progn (alert "FL: Hay LUU ban ve (SAVE) truoc.\nAnh se duoc luu ngay canh file DWG (cung thu muc),\nchep file DWG kem cac file anh Flycam_VN2000_*.jpg sang may khac la van thay anh.") (exit)))
     (setq dir (vl-string-right-trim "\\" (getvar "DWGPREFIX")))
     ;; file ket qua de o thu muc KHONG DAU (AppData) - AutoCAD cu doc duong dan co dau khong on dinh; thu muc anh do PowerShell tao
     (fc:mkdirs (strcat (getenv "LOCALAPPDATA") "\\FlycamBT\\run"))
     (setq res (strcat (getenv "LOCALAPPDATA") "\\FlycamBT\\run\\_ketqua.txt"))
     (if (findfile res) (vl-file-delete res))
     (princ "\nDang tai anh flycam (cua so PowerShell se tu dong khi xong)...")
     (setq ps (strcat (getenv "TEMP") "\\flycam_vn2000.ps1"))
     (if (findfile ps) (vl-file-delete ps))
     (progn
       (progn
         ;; PowerShell tu tai script moi nhat tu web (TLS 1.2), loi mang thi dung ban du phong tren may
         (setq cmd (strcat "powershell.exe -NoProfile -ExecutionPolicy Bypass -Command \""
                           "[Net.ServicePointManager]::SecurityProtocol=3072; $f='" ps "'; "
                           "try { (New-Object Net.WebClient).DownloadFile('" *FC-PS-URL* "?t=' + [DateTime]::Now.Ticks, $f) } catch { Write-Host ('Khong tai duoc script: ' + $_.Exception.Message) }; "
                           "if (-not (Test-Path $f)) { $f='" (vl-string-translate "'" "_" (if (fc:local-ps) (fc:local-ps) "")) "' }; "
                           "if (-not $f -or -not (Test-Path $f)) { Set-Content -Path '" res "' -Value 'LOI;Khong tai duoc script FL (kiem tra Internet) va khong co file flycam_vn2000.ps1 du phong.'; Start-Sleep 5; exit }; "
                           "& $f -E1 " (rtos (car p1) 2 3) " -N1 " (rtos (cadr p1) 2 3)
                           " -E2 " (rtos (car p2) 2 3) " -N2 " (rtos (cadr p2) 2 3)
                           " -OutDir '" (vl-string-translate "'" "_" dir) "' -ResFile '" res "'\""))
         (setq sh (vlax-create-object "WScript.Shell"))
         (vlax-invoke-method sh 'Run cmd 1 :vlax-true)
         (vlax-release-object sh)
         (if (not (findfile res))
           (progn (fc:clean-tmp dir) (princ "\nDa HUY: khong chen anh nao vao ban ve.") (alert "FL: Da huy - khong chen anh nao vao ban ve."))
           (progn
             (setq f (open res "r") n 0)
             (setq doc (vla-get-ActiveDocument (vlax-get-acad-object))
                   ms (vla-get-ModelSpace doc))
             (vla-StartUndoMark doc)
             ;; lop rieng cho anh
             (setq lay "FLYCAM_VN2000")
             (if (not (tblsearch "LAYER" lay)) (vla-add (vla-get-Layers doc) lay))
             (setq ss (ssadd))
             (while (setq line (read-line f))
               (setq parts (fc:split line ";"))
               (cond
                 ((= (car parts) "LOI") (princ (strcat "\nLOI: " (cadr parts))) (alert (strcat "FL - LOI:\n" (cadr parts))))
                 ((= (length parts) 6)
                  (setq err (vl-catch-all-apply
                    '(lambda ()
                       ;; duong dan day du (theo chuoi cua chinh AutoCAD); loi thi dung ten file tran (AutoCAD tu tim trong thu muc ban ve)
                       (setq obj (vl-catch-all-apply 'vla-AddRaster (list ms (strcat dir "\\" (nth 0 parts))
                                   (vlax-3d-point (list (atof (nth 1 parts)) (atof (nth 2 parts)) 0.0)) 1.0 0.0)))
                       (if (vl-catch-all-error-p obj)
                         (setq obj (vla-AddRaster ms (nth 0 parts) (vlax-3d-point (list (atof (nth 1 parts)) (atof (nth 2 parts)) 0.0)) 1.0 0.0)))
                       (vla-put-ImageWidth obj (atof (nth 3 parts)))
                       (vla-put-ImageHeight obj (atof (nth 4 parts)))
                       (vla-put-Rotation obj (atof (nth 5 parts)))
                       (vla-put-Layer obj lay)
                       (vl-catch-all-apply 'fc:clip-image
                         (list obj (atof (nth 1 parts)) (atof (nth 2 parts)) (atof (nth 3 parts)) (atof (nth 4 parts)) (atof (nth 5 parts))
                               (min (car p1) (car p2)) (min (cadr p1) (cadr p2)) (max (car p1) (car p2)) (max (cadr p1) (cadr p2))))
                       (ssadd (vlax-vla-object->ename obj) ss)
                       (setq n (1+ n)))))
                  (if (vl-catch-all-error-p err) (princ (strcat "\nKhong chen duoc anh " (nth 0 parts) ": " (vl-catch-all-error-message err)))))))
             (close f)
             (if (> n 0)
               (progn
                 (setq old (getvar "CMDECHO")) (setvar "CMDECHO" 0)
                 (command "_.DRAWORDER" ss "" "_B")
                 (vl-catch-all-apply '(lambda () (command "_.IMAGEQUALITY" "_H")))
                 (setvar "CMDECHO" old)
                 (princ (strcat "\nDa chen " (itoa n) " anh flycam dung toa do VN-2000 vao lop " lay ". Anh luu tai: " dir))))
             (vla-EndUndoMark doc)))))))
  (princ))

;; FLXOA: xoa toan bo anh flycam da chen (lop FLYCAM_VN2000) va go bo tham chieu anh
(defun c:FLXOA ( / ss i n doc d)
  (setq ss (ssget "_X" '((0 . "IMAGE") (8 . "FLYCAM_VN2000"))) n 0)
  (if (not ss) (princ "\nKhong co anh flycam nao trong ban ve.")
    (progn
      (setq doc (vla-get-ActiveDocument (vlax-get-acad-object)))
      (vla-StartUndoMark doc)
      (repeat (setq i (sslength ss))
        (setq d (vlax-ename->vla-object (ssname ss (setq i (1- i)))))
        (vla-Delete d) (setq n (1+ n)))
      (vla-EndUndoMark doc)
      (princ (strcat "\nDa xoa " (itoa n) " anh flycam khoi ban ve.")))))

;; ===== FLVE: bam vao giua mai nha / mo tren anh flycam -> tu do mep, ve polyline VN-2000 =====
(defun fc:img-list ( / ss i o org lst)
  (if (setq ss (ssget "_X" '((0 . "IMAGE") (8 . "FLYCAM_VN2000"))))
    (repeat (setq i (sslength ss))
      (setq o (vlax-ename->vla-object (ssname ss (setq i (1- i))))
            org (vlax-safearray->list (vlax-variant-value (vla-get-Origin o))))
      (setq lst (cons (list (itoa i) (vla-get-ImageFile o) (car org) (cadr org) (vla-get-ImageWidth o) (vla-get-ImageHeight o) (vla-get-Rotation o)) lst))))
  lst)
(defun fc:img-at (p imgs / r)
  (vl-some '(lambda (im / dx dy c s u v)
              (setq dx (- (car p) (nth 2 im)) dy (- (cadr p) (nth 3 im)) c (cos (nth 6 im)) s (sin (nth 6 im))
                    u (+ (* dx c) (* dy s)) v (- (* dy c) (* dx s)))
              (if (and (>= u 0) (<= u (nth 4 im)) (>= v 0) (<= v (nth 5 im))) im))
           imgs))
(defun c:FLVE ( / imgs p im pts used req res f ps cmd sh line parts doc ms arr pl n lay xy kw w1 w2)
  (setq imgs (fc:img-list))
  (cond
    ((not imgs) (alert "FLVE: Ban ve chua co anh flycam. Dung lenh FL de chen anh truoc."))
    (t
     (initget "Quet Bam")
     (setq kw (getkword "\nFLVE - Ve hien trang theo anh [Quet vung/Bam tung cai] <Quet>: "))
     (if (/= kw "Bam") (setq kw "Quet"))
     (if (= kw "Quet")
       (progn
         (setq w1 (getpoint "\nQuet vung - goc thu nhat: "))
         (if w1 (setq w2 (getcorner w1 "\nGoc doi dien: ")))
         (if (and w1 w2) (setq w1 (trans w1 1 0) w2 (trans w2 1 0) used imgs pts (list (list "W"))))))
     (if (= kw "Bam") (princ "\nBam vao GIUA tung mai nha / mo tren anh (bam nhieu cai), xong nhan Enter de ve."))
     (while (and (= kw "Bam") (setq p (getpoint "\nBam vao giua mai nha / mo (Enter = ve): ")))
       (setq p (trans p 1 0))
       (if (setq im (fc:img-at p imgs))
         (progn (setq pts (cons (cons (car im) p) pts))
                (if (not (assoc (car im) used)) (setq used (cons im used)))
                (grdraw (polar p (* 0.25 pi) 0.4) (polar p (* 1.25 pi) 0.4) 2) (grdraw (polar p (* 0.75 pi) 0.4) (polar p (* 1.75 pi) 0.4) 2))
         (princ "\nDiem nay nam ngoai anh flycam, bo qua.")))
     (if (not pts) (princ "\nKhong co diem nao.")
       (progn
         (fc:mkdirs (strcat (getenv "LOCALAPPDATA") "\\FlycamBT\\run"))
         (setq req (strcat (getenv "LOCALAPPDATA") "\\FlycamBT\\run\\_ve.txt")
               res (strcat (getenv "LOCALAPPDATA") "\\FlycamBT\\run\\_ve_kq.txt"))
         (if (findfile res) (vl-file-delete res))
         (setq f (open req "w"))
         (write-line (strcat "DIR;" (getvar "DWGPREFIX")) f)
         (foreach im used (write-line (strcat "IMG;" (nth 0 im) ";" (nth 1 im) ";" (rtos (nth 2 im) 2 4) ";" (rtos (nth 3 im) 2 4) ";"
                                              (rtos (nth 4 im) 2 4) ";" (rtos (nth 5 im) 2 4) ";" (rtos (nth 6 im) 2 10)) f))
         (if (= kw "Quet")
           (write-line (strcat "WIN;" (rtos (car w1) 2 3) ";" (rtos (cadr w1) 2 3) ";" (rtos (car w2) 2 3) ";" (rtos (cadr w2) 2 3)) f)
           (foreach q (reverse pts) (write-line (strcat "PT;" (car q) ";" (rtos (cadr q) 2 3) ";" (rtos (caddr q) 2 3)) f)))
         (close f)
         (setq ps (strcat (getenv "TEMP") "\\flycam_vn2000.ps1"))
         (if (findfile ps) (vl-file-delete ps))
         (setq cmd (strcat "powershell.exe -NoProfile -ExecutionPolicy Bypass -Command \""
                           "[Net.ServicePointManager]::SecurityProtocol=3072; $f='" ps "'; "
                           "try { (New-Object Net.WebClient).DownloadFile('" *FC-PS-URL* "?t=' + [DateTime]::Now.Ticks, $f) } catch { Write-Host ('Khong tai duoc script: ' + $_.Exception.Message) }; "
                           "if (-not (Test-Path $f)) { $f='" (vl-string-translate "'" "_" (if (fc:local-ps) (fc:local-ps) "")) "' }; "
                           "if (-not $f -or -not (Test-Path $f)) { Set-Content -Path '" res "' -Value 'LOI;Khong tai duoc script (kiem tra Internet).'; Start-Sleep 5; exit }; "
                           "& $f -Mode ve -E1 0 -N1 0 -E2 0 -N2 0 -OutDir '" (vl-string-translate "'" "_" (vl-string-right-trim "\\" (getvar "DWGPREFIX")))
                           "' -ReqFile '" req "' -ResFile '" res "'\""))
         (setq sh (vlax-create-object "WScript.Shell"))
         (vlax-invoke-method sh 'Run cmd 1 :vlax-true)
         (vlax-release-object sh)
         (redraw)
         (if (not (findfile res)) (alert "FLVE: Da huy.")
           (progn
             (setq doc (vla-get-ActiveDocument (vlax-get-acad-object)) ms (vla-get-ModelSpace doc) n 0 lay "FLYCAM_VE")
             (if (not (tblsearch "LAYER" lay)) (vla-put-Color (vla-add (vla-get-Layers doc) lay) 2))
             (vla-StartUndoMark doc)
             (setq f (open res "r"))
             (while (setq line (read-line f))
               (setq parts (fc:split line ";"))
               (cond
                 ((= (car parts) "LOI") (alert (strcat "FLVE - LOI:\n" (cadr parts))))
                 ((= (car parts) "NO") (princ (strcat "\nKhong do duoc mep tai diem " (cadr parts) ", " (caddr parts) " (mau mai khong ro / bi che).")))
                 ((= (car parts) "PL")
                  (setq xy (apply 'append (mapcar '(lambda (s / c) (setq c (fc:split s ",")) (list (atof (car c)) (atof (cadr c)))) (cdr parts))))
                  (setq arr (vlax-make-safearray vlax-vbDouble (cons 0 (1- (length xy)))))
                  (vlax-safearray-fill arr xy)
                  (setq pl (vla-AddLightWeightPolyline ms arr))
                  (vla-put-Closed pl :vlax-true) (vla-put-Layer pl lay)
                  (setq n (1+ n)))))
             (close f)
             (vla-EndUndoMark doc)
             (princ (strcat "\nDa ve " (itoa n) " doi tuong vao lop " lay ". Sai thi go U de bo."))))))))
  (princ))

;; FLDOI: dang xuat tai khoan FL tren may nay (lan sau go FL se hoi dang nhap lai)
(defun c:FLDOI ( / f)
  (setq f (strcat (getenv "LOCALAPPDATA") "\\FlycamBT\\acc.dat"))
  (if (findfile f) (progn (vl-file-delete f) (princ "\nDa dang xuat tai khoan FL tren may nay."))
    (princ "\nMay nay chua dang nhap tai khoan FL."))
  (princ))

(princ "\nDa nap FLYCAM VN-2000. Lenh: FL (lay anh) | FLVE (ve mep nha/mo) | FLXOA (xoa anh) | FLDOI (doi tai khoan). U = hoan tac ca lan chen.")
(princ)
