;;; ==========================================================================
;;;  FLYCAM VN-2000  -  Chen anh flycam Phuong Binh Tan vao AutoCAD dung toa do
;;;  Lenh: FLYCAM   (quet 2 goc vung can lay anh, ban ve dang o he VN-2000, don vi met)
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

;; Tai script PowerShell moi nhat tu web; loi mang thi dung ban kem theo file .lsp
;; Tai script PowerShell moi nhat tu web; loi mang thi dung ban kem theo file .lsp
(defun fc:get-ps (dst / http st ok)
  (setq ok nil)
  (vl-catch-all-apply
    '(lambda ()
       (setq http (vlax-create-object "MSXML2.ServerXMLHTTP.6.0"))
       (vlax-invoke-method http 'open "GET" (strcat *FC-PS-URL* "?t=" (rtos (getvar "CDATE") 2 6)) :vlax-false)
       (vlax-invoke-method http 'send)
       (if (= (vlax-get-property http 'status) 200)
         (progn
           (setq st (vlax-create-object "ADODB.Stream"))
           (vlax-put-property st 'Type 1)
           (vlax-invoke-method st 'Open)
           (vlax-invoke-method st 'Write (vlax-get-property http 'responseBody))
           (vlax-invoke-method st 'SaveToFile dst 2)
           (vlax-invoke-method st 'Close)
           (setq ok t)))))
  (if http (vlax-release-object http))
  (if st (vlax-release-object st))
  (cond ((and ok (findfile dst)) dst)
        ((and *FC-LSP-DIR* (findfile (strcat *FC-LSP-DIR* "\\flycam_vn2000.ps1"))) (strcat *FC-LSP-DIR* "\\flycam_vn2000.ps1"))
        (t nil)))

;; Huy: xoa anh lam do trong thu muc _tmp
(defun fc:clean-tmp (dir / tmp)
  (setq tmp (strcat dir "\\_tmp"))
  (if (vl-file-directory-p tmp)
    (progn (foreach f (vl-directory-files tmp "*.*" 1) (vl-file-delete (strcat tmp "\\" f)))
           (vl-catch-all-apply 'fc:rmdir (list tmp)))))
(defun fc:rmdir (d / fso) (setq fso (vlax-create-object "Scripting.FileSystemObject")) (vlax-invoke-method fso 'DeleteFolder d :vlax-true) (vlax-release-object fso))

(defun c:FLYCAM ( / p1 p2 dir ps res cmd sh f line parts doc ms obj n lay ss err old)
  (setq p1 (getpoint "\nFLYCAM - Chon goc thu nhat vung lay anh (toa do VN-2000): "))
  (if p1 (setq p2 (getcorner p1 "\nChon goc doi dien: ")))
  (if p1 (setq p1 (trans p1 1 0)))
  (if p2 (setq p2 (trans p2 1 0)))
  (cond
    ((not (and p1 p2)) (princ "\nDa huy."))
    ((or (< (min (car p1) (car p2)) 400000) (> (max (car p1) (car p2)) 800000)
         (< (min (cadr p1) (cadr p2)) 1000000) (> (max (cadr p1) (cadr p2)) 1400000))
     (princ "\nToa do khong phai VN-2000 (X ~ 590000, Y ~ 1190000). Kiem tra lai ban ve / UCS (dung UCS World)."))
    (t
     ;; thu muc luu anh: canh file DWG (neu duong dan khong dau), neu khong thi AppData
     (setq dir (if (and (= (getvar "DWGTITLED") 1) (fc:ascii-p (getvar "DWGPREFIX")))
                 (strcat (getvar "DWGPREFIX") "FlycamVN2000")
                 (strcat (getenv "LOCALAPPDATA") "\\FlycamBT\\img")))
     (if (not (fc:mkdirs dir)) (setq dir (strcat (getenv "TEMP") "\\FlycamVN2000")))
     (fc:mkdirs dir)
     (setq res (strcat dir "\\_ketqua.txt"))
     (if (findfile res) (vl-file-delete res))
     (princ "\nDang tai anh flycam (cua so PowerShell se tu dong khi xong)...")
     (setq ps (fc:get-ps (strcat (getenv "TEMP") "\\flycam_vn2000.ps1")))
     (if (not ps)
       (princ "\nKhong tai duoc script (kiem tra Internet) va khong thay file flycam_vn2000.ps1 canh file .lsp.")
       (progn
         (setq cmd (strcat "powershell.exe -NoProfile -ExecutionPolicy Bypass -File \"" ps "\""
                           " -E1 " (rtos (car p1) 2 3) " -N1 " (rtos (cadr p1) 2 3)
                           " -E2 " (rtos (car p2) 2 3) " -N2 " (rtos (cadr p2) 2 3)
                           " -OutDir \"" dir "\""))
         (setq sh (vlax-create-object "WScript.Shell"))
         (vlax-invoke-method sh 'Run cmd 1 :vlax-true)
         (vlax-release-object sh)
         (if (not (findfile res))
           (progn (fc:clean-tmp dir) (princ "\nDa HUY: khong chen anh nao vao ban ve."))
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
                 ((= (car parts) "LOI") (princ (strcat "\nLOI: " (cadr parts))))
                 ((= (length parts) 6)
                  (setq err (vl-catch-all-apply
                    '(lambda ()
                       (setq obj (vla-AddRaster ms (strcat dir "\\" (nth 0 parts))
                                   (vlax-3d-point (list (atof (nth 1 parts)) (atof (nth 2 parts)) 0.0)) 1.0 0.0))
                       (vla-put-ImageWidth obj (atof (nth 3 parts)))
                       (vla-put-ImageHeight obj (atof (nth 4 parts)))
                       (vla-put-Rotation obj (atof (nth 5 parts)))
                       (vla-put-Layer obj lay)
                       (ssadd (vlax-vla-object->ename obj) ss)
                       (setq n (1+ n)))))
                  (if (vl-catch-all-error-p err) (princ (strcat "\nKhong chen duoc anh " (nth 0 parts) ": " (vl-catch-all-error-message err)))))))
             (close f)
             (if (> n 0)
               (progn
                 (setq old (getvar "CMDECHO")) (setvar "CMDECHO" 0)
                 (command "_.DRAWORDER" ss "" "_B")
                 (setvar "CMDECHO" old)
                 (princ (strcat "\nDa chen " (itoa n) " anh flycam dung toa do VN-2000 vao lop " lay ". Anh luu tai: " dir))))
             (vla-EndUndoMark doc)))))))
  (princ))

;; Xoa toan bo anh flycam da chen (lop FLYCAM_VN2000) va go bo tham chieu anh
(defun c:FLYCAMXOA ( / ss i n doc d)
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

(princ "\nDa nap FLYCAM VN-2000. Lenh: FLYCAM (lay anh) | FLYCAMXOA (xoa toan bo anh flycam). U = hoan tac ca lan chen.")
(princ)
