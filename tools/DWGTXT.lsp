;;; ==========================================================================
;;;  DWGTXT.lsp  --  v1.0  (2026-12-22)
;;;  CHUYEN TOAN BO BAN VE DWG THANH VAN BAN  --  de nguoi hoac AI doc va
;;;  hinh dung duoc ban ve ma khong can mo AutoCAD
;;;
;;;  LENH:
;;;    DWG2TXT             Xuat ban ve ra <ten ban ve>_dwg.txt (UTF-8) canh file DWG
;;;    (dt:export "path")  Nhu tren nhung tu chon file, khong hoi gi (dung cho MCP)
;;;    (dt:run "me.lsp")   Chay 1 file lisp ve; loi thi hoan tac ca me (dung cho MCP)
;;;
;;;  Moi doi tuong = 1 dong, bat dau bang [HANDLE], theo thu tu co dinh
;;;    --> so sanh (diff) 2 lan xuat la thay ngay cai gi them / sua / xoa.
;;;  Loai doi tuong chua co mau rieng van duoc ghi day du ma DXF (raw).
;;;  Viec xuat CHI DOC, khong sua ban ve (chi dt:run moi ve). Can AutoCAD 2021+ (ghi file UTF-8).
;;; ==========================================================================

(vl-load-com)

(setq dt:*legend* '(
  "CACH DOC FILE NAY"
  "- Moi doi tuong 1 dong: [HANDLE] LOAI layer=\"...\" thuoc tinh... HANDLE la ma co dinh cua doi tuong trong DWG."
  "- Dong thut vao la phan con cua doi tuong phia tren (ATTRIB cua block, hang cua bang)."
  "- Toa do (x,y) hoac (x,y,z) theo he WORLD (WCS), don vi ban ve. x sang phai, y len tren. Khong ghi z = z la 0."
  "- Goc tinh bang do, nguoc chieu kim dong ho, 0 = huong +x."
  "- Khong ghi color / ltype / lweight = ByLayer (lay theo bang LAYER). lweight tinh bang mm."
  "- bbox=(goc duoi trai)-(goc tren phai): khung bao thuc te cua doi tuong."
  "- pts: cac dinh theo thu tu. {bulge=b} sau 1 dinh: doan tu dinh do den dinh sau la cung tron, b = tan(goc o tam / 4), b>0 la nguoc chieu kim dong ho."
  "- just: diem canh chu. L C R = trai giua phai, T M B = tren giua duoi (vd MC = chinh giua). at = toa do diem canh do."
  "- Trong chu: \\P = xuong dong, %%c = ky hieu duong kinh, %%d = do, %%p = cong tru, \\U+XXXX = ky tu Unicode. raw = noi dung goc con ma dinh dang MTEXT."
  "- INSERT = 1 lan chen block; hinh ben trong xem muc DINH NGHIA BLOCK (toa do o do tinh theo goc cua block). dong = tham so block dong: hinh that co the khac block goc, kich thuoc that xem bbox."
  "- DIMENSION: do = gia tri do duoc (da nhan DIMLFAC, ? = khong tinh duoc); text = chu ghi de (khong co = hien gia tri do). p13 p14 = goc 2 duong giong, p15 p16 = diem phu (dinh goc / diem tren cung), p10 = vi tri duong kich thuoc. dimvarNN = bien kich thuoc ghi de theo ma DXF (40 DIMSCALE, 41 DIMASZ, 140 DIMTXT, 144 DIMLFAC...)."
  "- LEADER / MULTILEADER: dinh dau tien cua duong dan la mui ten; diem_noi = cho noi voi chu."
  "- normal=(...) khac (0,0,1): doi tuong nam tren mat phang khac hoac bi lat (mirror); goc tinh trong mat phang do."
  "- dxf: cac cap ma DXF goc, dung cho loai doi tuong khong co mau rieng."
))

;;; ========================= DINH DANG GIA TRI ==============================

;; so -> chuoi gon, khong phu thuoc DIMZIN
(defun dt:n (x / s)
  (if (= (type x) 'INT)
    (itoa x)
    (progn
      (setq s (rtos x 2 4))
      (if (vl-string-search "." s)
        (setq s (vl-string-right-trim "." (vl-string-right-trim "0" s))))
      (cond ((member s '("" "-" "-0")) "0")
            ((= (substr s 1 1) ".") (strcat "0" s))
            ((= (substr s 1 2) "-.") (strcat "-0" (substr s 2)))
            (T s)))))

(defun dt:deg (a) (dt:n (/ (* 180.0 a) pi)))

(defun dt:p (p / z)
  (setq z (if (caddr p) (dt:n (caddr p)) "0"))
  (strcat "(" (dt:n (car p)) "," (dt:n (cadr p)) (if (= z "0") "" (strcat "," z)) ")"))

(defun dt:rep (old new s / p r)
  (setq r "")
  (while (setq p (vl-string-search old s))
    (setq r (strcat r (substr s 1 p) new)
          s (substr s (+ p (strlen old) 1))))
  (strcat r s))

;; chuoi trong ngoac kep, luon nam tren 1 dong
(defun dt:q (s)
  (strcat "\"" (dt:rep "\"" "\\\"" (dt:rep "\n" "\\P" (vl-string-translate "\r\t" "  " s))) "\""))

(defun dt:g (c d) (cdr (assoc c d)))

(defun dt:all (c d)
  (mapcar 'cdr (vl-remove-if-not '(lambda (x) (= (car x) c)) d)))

;; " ten=gia tri" ; "" neu khong co hoac bang gia tri mac dinh
(defun dt:kv (k v def)
  (cond ((or (null v) (equal v def 1e-9)) "")
        ((= (type v) 'STR) (strcat " " k "=" (dt:q v)))
        ((listp v) (strcat " " k "=" (dt:p v)))
        (T (strcat " " k "=" (dt:n v)))))

(defun dt:ang (k v) (if (or (null v) (equal v 0.0 1e-9)) "" (strcat " " k "=" (dt:deg v))))

;; diem OCS -> WCS theo vector phap tuyen (ma 210)
(defun dt:w (p d / n)
  (setq n (dt:g 210 d))
  (if (or (null n) (equal n '(0.0 0.0 1.0) 1e-9))
    p
    (trans (list (car p) (cadr p) (if (caddr p) (caddr p) 0.0)) n 0)))

(defun dt:pw (k c d) (if (assoc c d) (strcat " " k "=" (dt:p (dt:w (dt:g c d) d))) ""))

;; ten cua doi tuong ma 'code' tro toi (style, imagedef...)
(defun dt:refname (code d / e)
  (if (and (setq e (dt:g code d)) (setq e (entget e))) (dt:g 2 e)))

;; bo ma dinh dang MTEXT, giu \P
(defun dt:plain (s / i n c c2 out)
  (setq i 1 n (strlen s) out "")
  (while (<= i n)
    (setq c (substr s i 1))
    (cond
      ((or (= c "{") (= c "}")) (setq i (1+ i)))
      ((/= c "\\") (setq out (strcat out c) i (1+ i)))
      (T
       (setq c2 (substr s (1+ i) 1) i (+ i 2))
       (cond
         ((= c2 "P") (setq out (strcat out "\\P")))
         ((= c2 "~") (setq out (strcat out " ")))
         ((= c2 "U") (setq out (strcat out "\\U")))
         ((member c2 '("\\" "{" "}")) (setq out (strcat out c2)))
         ((member c2 '("f" "F" "H" "W" "T" "Q" "A" "C" "c" "p" "S"))
          (while (and (<= i n) (/= (setq c (substr s i 1)) ";"))
            (if (= c2 "S")
              (setq out (strcat out (if (member c '("^" "#")) "/" c))))
            (setq i (1+ i)))
          (setq i (1+ i)))))))
  out)

(defun dt:mtext (s / p)
  (setq p (dt:plain s))
  (strcat " text=" (dt:q p) (if (= p s) "" (strcat " raw=" (dt:q s)))))

;;; ========================= HINH HOC =======================================

;; goi f, nil neu loi
;; (ten bien rieng: f chay trong pham vi dong, khong duoc che bien cua ham goi)
(defun dt:try (dt:f / dt:r)
  (setq dt:r (vl-catch-all-apply dt:f nil))
  (if (vl-catch-all-error-p dt:r) nil dt:r))

;; chieu dai, dien tich (neu kin) cua duong cong
(defun dt:curve (e / l a)
  (setq l (dt:try '(lambda () (vlax-curve-getDistAtParam e (vlax-curve-getEndParam e))))
        a (dt:try '(lambda () (if (vlax-curve-isClosed e) (vlax-curve-getArea e)))))
  (strcat (dt:kv "dai" l nil) (dt:kv "dientich" a nil)))

;; khung bao; dong thoi mo rong khung bao cua ca khong gian (bien ext cua dt:dump)
(defun dt:bbox (e / a b)
  (if (dt:try '(lambda ()
                 (vla-GetBoundingBox (vlax-ename->vla-object e) 'a 'b)
                 (setq a (vlax-safearray->list a) b (vlax-safearray->list b))))
    (progn
      (setq ext (if ext
                  (list (mapcar 'min (car ext) a) (mapcar 'max (cadr ext) b))
                  (list a b)))
      (strcat " bbox=" (dt:p a) "-" (dt:p b)))
    ""))

;; cac dinh cua LWPOLYLINE
(defun dt:lwpts (d / z r cw)
  (setq z (cond ((dt:g 38 d)) (0.0)) r "" cw (dt:g 43 d))
  (foreach x d
    (cond
      ((= (car x) 10)
       (setq r (strcat r " " (dt:p (dt:w (list (cadr x) (caddr x) z) d)))))
      ((and (= (car x) 42) (not (equal (cdr x) 0.0 1e-9)))
       (setq r (strcat r "{bulge=" (dt:n (cdr x)) "}")))
      ((and (null cw) (member (car x) '(40 41)) (not (equal (cdr x) 0.0 1e-9)))
       (setq r (strcat r "{" (if (= (car x) 40) "w1=" "w2=") (dt:n (cdr x)) "}")))))
  r)

;; cac dinh cua POLYLINE kieu cu / 3D / mesh
(defun dt:plpts (e d / r v f)
  (setq r "")
  (while (and (setq e (entnext e)) (setq v (entget e)) (= (dt:g 0 v) "VERTEX"))
    (setq f (dt:g 70 v))
    (cond
      ((= 128 (logand f 192))
       (setq r (strcat r " mat(" (itoa (cond ((dt:g 71 v)) (0))) "," (itoa (cond ((dt:g 72 v)) (0)))
                       "," (itoa (cond ((dt:g 73 v)) (0))) "," (itoa (cond ((dt:g 74 v)) (0))) ")")))
      ((= 0 (logand f 16))
       (setq r (strcat r " " (dt:p (dt:w (dt:g 10 v) d))
                       (if (equal (cond ((dt:g 42 v)) (0.0)) 0.0 1e-9) ""
                         (strcat "{bulge=" (dt:n (dt:g 42 v)) "}")))))))
  r)

;; duong bien cua HATCH: cac cap ma tu 91 den 75
(defun dt:hatchpaths (d / r on c v pl et)
  (setq r "")
  (foreach x d
    (setq c (car x) v (cdr x))
    (cond
      ((= c 91) (setq on T))
      ((= c 75) (setq on nil))
      ((not on))
      ((= c 92) (setq r (strcat r " | bien:") pl (/= 0 (logand 2 v)) et 0))
      ((and (= c 72) (not pl))
       (setq et v r (strcat r (cond ((nth v '("" "" " cung" " elip" " spline"))) ("")))))
      ((and (= c 73) (= et 2) (= v 0)) (setq r (strcat r "{thuan_kim_dong_ho}")))
      ((and (= c 11) (= et 3)) (setq r (strcat r "{truc_lon=" (dt:p v) "}")))
      ((member c '(10 11))
       (setq r (strcat r (if (and (= c 11) (= et 1)) "-" " ") (dt:p (dt:w v d)))))
      ((and (= c 40) (member et '(2 3)))
       (setq r (strcat r (if (= et 2) "{r=" "{tile_truc=") (dt:n v) "}")))
      ((member c '(50 51)) (setq r (strcat r (if (= c 50) "{goc=" "{den=") (dt:deg v) "}")))
      ((and pl (= c 42) (not (equal v 0.0 1e-9))) (setq r (strcat r "{bulge=" (dt:n v) "}")))
      ((= c 330) (setq r (strcat r " nguon=" (dt:val v))))))
  r)

;;; ========================= TUNG LOAI DOI TUONG ============================

;; TEXT / ATTRIB / ATTDEF ; vc = ma cua kieu canh doc (73 voi TEXT, 74 voi con lai)
(defun dt:text (d vc / h v)
  (setq h (cond ((dt:g 72 d)) (0)) v (cond ((dt:g vc d)) (0)))
  (strcat
    (dt:pw "at" (if (= 0 h v) 10 11) d)
    (if (and (= v 0) (member h '(3 5))) (dt:pw "tu" 10 d) "")
    " h=" (dt:n (dt:g 40 d))
    " just=" (if (= v 0)
               (nth h '("L" "C" "R" "ALIGN" "M" "FIT"))
               (strcat (nth v '("" "B" "M" "T")) (cond ((nth h '("L" "C" "R"))) (""))))
    (dt:ang "goc" (dt:g 50 d))
    (dt:kv "rong" (dt:g 41 d) 1.0)
    (dt:ang "nghieng" (dt:g 51 d))
    (dt:kv "lat" (dt:g 71 d) 0)
    (dt:kv "style" (dt:g 7 d) nil)))

;; ten that cua block: block dong *U.. -> ten block goc
(defun dt:blkname (nm / d h)
  (if (and (wcmatch nm "`*U*")
           (setq d (entget (tblobjname "BLOCK" nm)))
           (setq d (entget (dt:g 330 d) '("AcDbBlockRepBTag")))
           (setq h (dt:g 1005 (cdadr (assoc -3 d))))
           (setq h (handent h)))
    (dt:g 2 (entget h))
    nm))

(defun dt:dynprops (e / r v)
  (setq r "")
  (dt:try '(lambda ()
    (foreach p (vlax-safearray->list (vlax-variant-value
                 (vla-GetDynamicBlockProperties (vlax-ename->vla-object e))))
      (setq v (vlax-variant-value (vla-get-Value p)))
      (if (and (/= (type v) 'SAFEARRAY) (/= (vla-get-PropertyName p) "Origin"))
        (setq r (strcat r (if (= r "") "" "; ") (vla-get-PropertyName p) "="
                        (if (= (type v) 'STR) v (dt:n v))))))))
  (if (= r "") "" (strcat " dong=" (dt:q r))))

(defun dt:insert (e d)
  (strcat
    " block=" (dt:q (dt:blkname (dt:g 2 d))) (dt:pw "at" 10 d)
    (if (and (equal (dt:g 41 d) (dt:g 42 d) 1e-9) (equal (dt:g 41 d) (dt:g 43 d) 1e-9))
      (dt:kv "scale" (dt:g 41 d) 1.0)
      (strcat " scale=" (dt:n (dt:g 41 d)) "/" (dt:n (dt:g 42 d)) "/" (dt:n (dt:g 43 d))))
    (dt:ang "goc" (dt:g 50 d))
    (if (or (> (dt:g 70 d) 1) (> (dt:g 71 d) 1))
      (strcat " mang=" (itoa (dt:g 70 d)) "cot x " (itoa (dt:g 71 d)) "hang buoc="
              (dt:n (dt:g 44 d)) "/" (dt:n (dt:g 45 d)))
      "")
    (dt:dynprops e)))

;; he so DIMLFAC dang ap dung: ghi de rieng -> dimstyle -> 1
(defun dt:lfac (d / x)
  (cond ((setq x (member '(1070 . 144) (cdr (assoc "ACAD" (dt:g -3 (entget (dt:g -1 d) '("ACAD")))))))
         (cdadr x))
        ((dt:g 144 (tblsearch "DIMSTYLE" (dt:g 3 d))))
        (1.0)))

(defun dt:dimension (d / ty m r)
  (setq ty (logand 7 (dt:g 70 d)) m (dt:g 42 d) r "")
  (if (or (null m) (minusp m))                  ; file cu de -1: chua tinh -> tu tinh tu cac diem
    (setq m (* (dt:lfac d) (cond ((= ty 0) (abs (* (distance (dt:g 13 d) (dt:g 14 d))
                                    (cos (- (angle (dt:g 13 d) (dt:g 14 d)) (dt:g 50 d))))))
                  ((= ty 1) (distance (dt:g 13 d) (dt:g 14 d)))
                  ((member ty '(3 4)) (distance (dt:g 10 d) (dt:g 15 d)))
                  (T 0.0)))))
  (foreach c (cdr (assoc ty '((0 13 14) (1 13 14) (2 13 14 15 16) (3 15) (4 15) (5 13 14 15) (6 13 14))))
    (setq r (strcat r " p" (itoa c) "=" (dt:p (dt:g c d)))))
  (strcat
    " kieu=" (nth ty '("THANG" "ALIGNED" "GOC" "DUONGKINH" "BANKINH" "GOC3DIEM" "TOADO" "?"))
    " do=" (cond ((equal m 0.0 1e-12) "?") ((member ty '(2 5)) (dt:deg m)) (T (dt:n m)))
    (dt:kv "text" (dt:g 1 d) "")
    r " p10=" (dt:p (dt:g 10 d)) (dt:pw "chu_tai" 11 d)
    (if (= ty 0) (dt:ang "goc" (dt:g 50 d)) "")
    (dt:kv "style" (dt:g 3 d) nil)
    (dt:dimover d)))

;; bien kich thuoc ghi de rieng cho doi tuong (xdata ACAD / DSTYLE)
(defun dt:dimover (d / r c)
  (setq r "")
  (foreach x (cdr (assoc "ACAD" (dt:g -3 (entget (dt:g -1 d) '("ACAD")))))
    (cond
      ((and (null c) (= (car x) 1070)) (setq c (cdr x)))
      (c (setq r (strcat r " dimvar" (itoa c) "=" (dt:val (cdr x))) c nil))))
  r)

;; MULTILEADER: chu, block, cac nhanh (cap ma long nhau: LEADER{ ... LEADER_LINE{ ... } })
(defun dt:mleader (d / txt r in ld b sty)
  (setq r "")
  (foreach x d
    (cond
      ((equal x '(302 . "LEADER{")) (setq ld T))
      ((= (car x) 303) (setq ld nil))
      ((equal x '(304 . "LEADER_LINE{")) (setq in T r (strcat r " | nhanh:")))
      ((= (car x) 304) (setq txt (cdr x)))
      ((= (car x) 305) (setq in nil))
      ((and in (= (car x) 10)) (setq r (strcat r " " (dt:p (cdr x)))))
      ((and ld (= (car x) 10)) (setq r (strcat r " | diem_noi=" (dt:p (cdr x)))))
      ((and (= (car x) 340) (= "MLEADERSTYLE" (dt:g 0 (setq b (entget (cdr x)))))) (setq sty (dt:g 3 b)))))
  (strcat (dt:kv "chu_tai" (dt:g 12 d) nil)
          (if txt (strcat (dt:kv "h" (dt:g 41 d) nil) (dt:mtext txt)) "")
          (if (and (= 1 (dt:g 172 d)) (setq b (dt:refname 344 d))) (strcat " block=" (dt:q b)) "")
          (dt:kv "style" sty nil)
          r))

(defun dt:viewport (d / s w c)
  (setq s (/ (dt:g 45 d) (dt:g 41 d)) w (* 0.5 s (dt:g 40 d)) c (dt:g 12 d))
  (strcat
    " at=" (dt:p (dt:g 10 d)) " rong=" (dt:n (dt:g 40 d)) " cao=" (dt:n (dt:g 41 d))
    (if (= 1 (dt:g 69 d)) " (khung giay tong cua layout, bo qua)"
      (strcat
        " tile=1:" (dt:n s)
        (if (and (equal (dt:g 16 d) '(0.0 0.0 1.0) 1e-6) (equal (dt:g 51 d) 0.0 1e-6))
          (progn
            (setq c (list (+ (car c) (car (dt:g 17 d))) (+ (cadr c) (cadr (dt:g 17 d)))))
            (strcat " nhin_model=" (dt:p (list (- (car c) w) (- (cadr c) (* 0.5 (dt:g 45 d))))) "-"
                    (dt:p (list (+ (car c) w) (+ (cadr c) (* 0.5 (dt:g 45 d)))))))
          (strcat " huong_nhin=" (dt:p (dt:g 16 d)) " dich=" (dt:p (dt:g 17 d))
                  " tam=" (dt:p c) (dt:ang "xoay" (dt:g 51 d))))
        (if (= 0 (logand 131072 (dt:g 90 d))) "" " TAT")
        (if (= 0 (logand 16384 (dt:g 90 d))) "" " KHOA")
        (if (dt:all 331 d)
          (strcat " layer_dong_bang="
                  (dt:q (apply 'strcat (mapcar '(lambda (x) (strcat (dt:g 2 (entget x)) "; ")) (dt:all 331 d)))))
          "")))))

;; o cua TABLE (can ActiveX) -> cac dong con
(defun dt:tablerows (e / o i j s)
  (setq o (dt:try '(lambda () (vlax-ename->vla-object e))) i 0)
  (if (null o)
    (dt:put "    (khong doc duoc o cua bang: thieu ActiveX)")
    (repeat (vla-get-Rows o)
      (setq j 0 s "")
      (repeat (vla-get-Columns o)
        (setq s (strcat s (if (= j 0) "" " | ")
                        (dt:q (dt:plain (cond ((dt:try '(lambda () (vla-GetText o i j)))) (""))))) j (1+ j)))
      (dt:put (strcat "    hang " (itoa (setq i (1+ i))) ": " s)))))

;; gia tri DXF bat ky -> chuoi
(defun dt:val (v)
  (cond ((= (type v) 'ENAME) (strcat "<" (cond ((dt:g 5 (entget v))) ("?")) ">"))
        ((= (type v) 'STR) (dt:q v))
        ((listp v) (dt:p v))
        ((numberp v) (dt:n v))
        (T (vl-princ-to-string v))))

;; loai chua co mau rieng: ghi het ma DXF, tru du lieu nhi phan / ACIS da ma hoa
(defun dt:raw (d skip / r)
  (setq r " dxf:")
  (foreach x d
    (if (not (or (member (car x) '(-1 0 5 6 8 48 60 62 67 100 102 210 310 330 360 370 410 420 440))
                 (member (car x) skip)))
      (setq r (strcat r " " (itoa (car x)) "=" (dt:val (cdr x))))))
  r)

(defun dt:detail (e d ty / v)
  (cond
    ((= ty "LINE")
     (strcat (dt:kv "p1" (dt:g 10 d) nil) (dt:kv "p2" (dt:g 11 d) nil)
             " dai=" (dt:n (distance (dt:g 10 d) (dt:g 11 d)))
             " goc=" (dt:deg (angle (dt:g 10 d) (dt:g 11 d)))))
    ((= ty "LWPOLYLINE")
     (strcat (if (= 1 (logand 1 (dt:g 70 d))) " KIN" " HO") (dt:kv "rong" (dt:g 43 d) 0.0)
             (dt:curve e) " pts=" (dt:lwpts d)))
    ((= ty "POLYLINE")
     (setq v (dt:g 70 d))
     (strcat (cond ((/= 0 (logand 8 v)) " 3D") ((/= 0 (logand 16 v)) " MESH")
                   ((/= 0 (logand 64 v)) " POLYFACE") (T " 2D"))
             (if (= 1 (logand 1 v)) " KIN" " HO") (dt:kv "rong" (dt:g 40 d) 0.0)
             (dt:curve e) " pts=" (dt:plpts e d)))
    ((= ty "CIRCLE") (strcat (dt:pw "tam" 10 d) (dt:kv "r" (dt:g 40 d) nil)))
    ((= ty "ARC")
     (strcat (dt:pw "tam" 10 d) (dt:kv "r" (dt:g 40 d) nil)
             " goc=" (dt:deg (dt:g 50 d)) ".." (dt:deg (dt:g 51 d))
             " tu=" (dt:p (vlax-curve-getStartPoint e)) " den=" (dt:p (vlax-curve-getEndPoint e))
             (dt:curve e)))
    ((= ty "ELLIPSE")
     (strcat (dt:kv "tam" (dt:g 10 d) nil) (dt:kv "truc_lon" (dt:g 11 d) nil) (dt:kv "tile_truc" (dt:g 40 d) nil)
             (if (vlax-curve-isClosed e) ""
               (strcat " tu=" (dt:p (vlax-curve-getStartPoint e)) " den=" (dt:p (vlax-curve-getEndPoint e))))
             (dt:curve e)))
    ((= ty "SPLINE")
     (strcat " bac=" (itoa (dt:g 71 d)) (if (= 1 (logand 1 (dt:g 70 d))) " KIN" " HO") (dt:curve e)
             (if (dt:all 11 d)
               (strcat " di_qua= " (apply 'strcat (mapcar '(lambda (p) (strcat (dt:p p) " ")) (dt:all 11 d))))
               "")
             " dieu_khien= " (apply 'strcat (mapcar '(lambda (p) (strcat (dt:p p) " ")) (dt:all 10 d)))))
    ((= ty "POINT") (dt:kv "at" (dt:g 10 d) nil))
    ((member ty '("XLINE" "RAY")) (strcat (dt:kv "qua" (dt:g 10 d) nil) (dt:kv "huong" (dt:g 11 d) nil)))
    ((member ty '("SOLID" "TRACE" "3DFACE"))
     (strcat (dt:pw "p1" 10 d) (dt:pw "p2" 11 d) (dt:pw "p3" 12 d) (dt:pw "p4" 13 d)))
    ((= ty "TEXT") (strcat (dt:text d 73) " text=" (dt:q (dt:g 1 d))))
    ((= ty "ATTRIB")
     (strcat " tag=" (dt:q (dt:g 2 d)) (dt:text d 74) (if (= 1 (logand 1 (dt:g 70 d))) " AN" "")
             " text=" (dt:q (dt:g 1 d))))
    ((= ty "ATTDEF")
     (strcat " tag=" (dt:q (dt:g 2 d)) (dt:kv "prompt" (dt:g 3 d) "") (dt:text d 74)
             (if (= 1 (logand 1 (dt:g 70 d))) " AN" "") " macdinh=" (dt:q (dt:g 1 d))))
    ((= ty "MTEXT")
     (strcat (dt:kv "at" (dt:g 10 d) nil) " h=" (dt:n (dt:g 40 d))
             " just=" (nth (1- (dt:g 71 d)) '("TL" "TC" "TR" "ML" "MC" "MR" "BL" "BC" "BR"))
             (dt:kv "rong_khung" (dt:g 41 d) 0.0)
             (if (setq v (dt:g 11 d)) (dt:ang "goc" (angle '(0.0 0.0) v)) (dt:ang "goc" (dt:g 50 d)))
             (dt:kv "style" (dt:g 7 d) nil)
             (dt:mtext (strcat (apply 'strcat (dt:all 3 d)) (dt:g 1 d)))))
    ((= ty "INSERT") (dt:insert e d))
    ((= ty "DIMENSION") (dt:dimension d))
    ((= ty "LEADER")
     (strcat (dt:kv "style" (dt:g 3 d) nil) (if (= 0 (dt:g 71 d)) " KHONG_MUI_TEN" "")
             (if (setq v (dt:g 340 d)) (strcat " chu_thich=" (dt:val v)) "") (dt:dimover d) " pts= "
             (apply 'strcat (mapcar '(lambda (p) (strcat (dt:p p) " ")) (dt:all 10 d)))))
    ((= ty "MULTILEADER") (dt:mleader d))
    ((= ty "HATCH")
     (strcat (if (= 1 (dt:g 70 d)) " mau_dac"
               (strcat (dt:kv "pattern" (dt:g 2 d) nil) (dt:kv "scale" (dt:g 41 d) nil) (dt:ang "goc" (dt:g 52 d))))
             (if (= 1 (dt:g 450 d)) (dt:kv "gradient" (dt:g 470 d) nil) "")
             (dt:kv "dientich" (dt:try '(lambda () (vla-get-Area (vlax-ename->vla-object e)))) nil)
             (dt:hatchpaths d)))
    ((= ty "VIEWPORT") (dt:viewport d))
    ((= ty "ACAD_TABLE")
     (strcat (dt:kv "at" (dt:g 10 d) nil) " hang=" (itoa (dt:g 91 d)) " cot=" (itoa (dt:g 92 d))
             " cao_hang=" (apply 'strcat (mapcar '(lambda (x) (strcat (dt:n x) "/")) (dt:all 141 d)))
             " rong_cot=" (apply 'strcat (mapcar '(lambda (x) (strcat (dt:n x) "/")) (dt:all 142 d)))))
    ((or (= ty "IMAGE") (wcmatch ty "*UNDERLAY"))
     (strcat (dt:kv "file" (dt:g 1 (entget (dt:g 340 d))) nil) (dt:raw d '(90 91 14 11012 340 360))))
    ((member ty '("3DSOLID" "REGION" "BODY" "SURFACE" "EXTRUDEDSURFACE" "LOFTEDSURFACE"
                  "REVOLVEDSURFACE" "SWEPTSURFACE" "PLANESURFACE" "NURBSURFACE"))
     (strcat (dt:kv "the_tich" (dt:try '(lambda () (vla-get-Volume (vlax-ename->vla-object e)))) nil)
             (dt:kv "dientich" (dt:try '(lambda () (vla-get-Area (vlax-ename->vla-object e)))) nil)
             " (hinh khoi ACIS, chi ghi khung bao)"))
    (T (dt:raw d nil))))

(defun dt:color (d / c)
  (cond ((setq c (dt:g 420 d))
         (strcat " color=RGB(" (itoa (lsh c -16)) "," (itoa (logand 255 (lsh c -8))) "," (itoa (logand 255 c)) ")"))
        ((or (null (setq c (dt:g 62 d))) (= c 256)) "")
        ((= c 0) " color=ByBlock")
        (T (strcat " color=" (itoa (abs c))))))

;; mau / net / an hien khac ByLayer
(defun dt:props (d / c)
  (strcat
    " layer=" (dt:q (dt:g 8 d))
    (dt:color d)
    (if (= "BYLAYER" (strcase (cond ((dt:g 6 d)) ("ByLayer")))) "" (strcat " ltype=" (dt:q (dt:g 6 d))))
    (dt:kv "ltscale" (dt:g 48 d) 1.0)
    (dt:lw (dt:g 370 d) " lweight=")
    (if (and (setq c (dt:g 440 d)) (= 2 (lsh c -24)))
      (strcat " trongsuot=" (dt:n (fix (+ 0.5 (* 100.0 (- 1.0 (/ (logand 255 c) 255.0)))))) "%")
      "")
    (if (= 1 (dt:g 60 d)) " AN" "")
    (if (or (null (dt:g 210 d)) (equal (dt:g 210 d) '(0.0 0.0 1.0) 1e-9)) "" (dt:kv "normal" (dt:g 210 d) nil))))

(defun dt:lw (w k)
  (cond ((or (null w) (= w -1)) "")
        ((= w -2) (strcat k "ByBlock"))
        ((= w -3) (strcat k "Default"))
        (T (strcat k (dt:n (/ w 100.0))))))

;;; ========================= QUET BAN VE ====================================

(defun dt:put (s) (setq lines (cons s lines)))

(defun dt:line (e d ty / r)
  ;; 1 doi tuong hong khong duoc lam mat ca ban xuat -> ghi ma DXF tho
  (setq r (vl-catch-all-apply 'dt:detail (list e d ty)))
  (if (vl-catch-all-error-p r)
    (setq r (strcat " LOI_DOC=" (dt:q (vl-catch-all-error-message r)) (dt:raw d nil))))
  (strcat "[" (dt:g 5 d) "] " ty (dt:props d) r
          (if (member ty '("LINE" "CIRCLE" "POINT" "XLINE" "RAY" "VIEWPORT"))
            (progn (if (member ty '("LINE" "CIRCLE")) (dt:bbox e)) "")
            (dt:bbox e))))

(defun dt:count (k lst / a)
  (if (setq a (assoc k lst))
    (subst (cons k (1+ (cdr a))) a lst)
    (cons (cons k 1) lst)))

(defun dt:tally (lst)
  (apply 'strcat
    (mapcar '(lambda (x) (strcat (car x) "=" (itoa (cdr x)) "  "))
            (vl-sort lst '(lambda (a b) (< (car a) (car b)))))))

;; quet cac doi tuong cua 1 block / khong gian. Tra ve (so_doi_tuong dong_tong_ket cac_dong)
;; tab = ten layout, nil neu la block: entnext di tiep tu Model sang layout nen phai chan theo ma 410
(defun dt:dump (blk tab / lines ext types lays e d ty a n)
  (setq n 0 e (entnext (tblobjname "BLOCK" blk)))
  (while (and e (setq d (entget e)) (or (null tab) (= tab (cond ((dt:g 410 d)) (tab)))))
    (setq ty (dt:g 0 d))
    (if (not (member ty '("VERTEX" "SEQEND" "ATTRIB" "ENDBLK")))
      (progn
        (setq n (1+ n) types (dt:count ty types) lays (dt:count (dt:g 8 d) lays))
        (dt:put (dt:line e d ty))
        (cond
          ((= ty "ACAD_TABLE") (dt:tablerows e))
          ((and (= ty "INSERT") (= 1 (dt:g 66 d)))
           (setq a e)
           (while (and (setq a (entnext a)) (= "ATTRIB" (dt:g 0 (setq d (entget a)))))
             (dt:put (strcat "    " (dt:line a d "ATTRIB"))))))))
    (setq e (entnext e)))
  (list n
        (strcat "So doi tuong: " (itoa n)
                (if ext (strcat "   Khung bao: " (dt:p (car ext)) "-" (dt:p (cadr ext))) "")
                "\nTheo loai:  " (dt:tally types)
                "\nTheo layer: " (dt:tally lays))
        (reverse lines)))

(defun dt:tbl (name / r x)
  (setq x (tblnext name T))
  (while x
    (if (not (wcmatch (dt:g 2 x) "*|*")) (setq r (cons x r)))
    (setq x (tblnext name)))
  (reverse r))

(defun dt:dict (name / d)
  (if (setq d (dictsearch (namedobjdict) name)) (dt:all 350 d)))

;; LAYOUT: ((thu_tu_tab ten ten_block du_lieu_dxf)...) theo thu tu tab, Model dau tien
(defun dt:layouts (/ r d x)
  (foreach e (cond ((dt:dict "ACAD_LAYOUT")) ((dt:all 360 (dictsearch (namedobjdict) "ACAD_LAYOUT"))))
    (setq d (entget e) x (cdr (member '(100 . "AcDbLayout") d)))
    (setq r (cons (list (dt:g 71 x) (dt:g 1 x) (dt:g 2 (entget (dt:g 330 x))) d x) r)))
  (vl-sort r '(lambda (a b) (< (car a) (car b)))))

(defun dt:units (n)
  (cond ((nth n '("khong khai bao" "inch" "feet" "mile" "mm" "cm" "m" "km"))) (T (strcat "INSUNITS=" (itoa n)))))

;; Xuat toan bo ban ve ra file. Tra ve chuoi ket qua, bat dau bang "LOI" neu hong.
(defun dt:export (path / f w r d x total)
  (defun w (s) (write-line s f))
  (setq total 0)
  (if (null (setq f (open path "w" "utf8")))
    (strcat "LOI: khong ghi duoc file " path)
    (progn
      (setq r (vl-catch-all-apply 'dt:write nil))
      (close f)
      (if (vl-catch-all-error-p r)
        (strcat "LOI: " (vl-catch-all-error-message r) " - file chua day du: " path)
        (strcat "OK: " (itoa total) " doi tuong -> " path)))))

(defun dt:write ()
  (w (strcat "BAN VE: " (getvar "DWGPREFIX") (getvar "DWGNAME")))
  (w "")
  (foreach s dt:*legend* (w s))

  (w "\n== THONG TIN CHUNG ==")
  (w (strcat "Don vi: " (dt:units (getvar "INSUNITS")) "   LTSCALE=" (dt:n (getvar "LTSCALE"))
             "   DIMSCALE=" (dt:n (getvar "DIMSCALE")) "   ACADVER=" (getvar "ACADVER")))
  (w (strcat "Hien hanh: tab=" (dt:q (getvar "CTAB")) " layer=" (dt:q (getvar "CLAYER"))
             " textstyle=" (dt:q (getvar "TEXTSTYLE")) " dimstyle=" (dt:q (getvar "DIMSTYLE"))))
  (if (= 0 (getvar "WORLDUCS"))
    (w (strcat "CHU Y: dang dung UCS khac World: goc=" (dt:p (getvar "UCSORG")) " truc_x=" (dt:p (getvar "UCSXDIR"))
               ". Toa do trong file nay van la WCS.")))

  (w "\n== LAYER ==")
  (foreach x (dt:tbl "LAYER")
    (setq d (entget (tblobjname "LAYER" (dt:g 2 x))))
    (w (strcat (dt:q (dt:g 2 d)) (dt:color d)
               " ltype=" (dt:q (dt:g 6 d)) (dt:lw (dt:g 370 d) " lweight=")
               (if (minusp (dt:g 62 d)) " TAT" "")
               (if (= 1 (logand 1 (dt:g 70 d))) " DONG_BANG" "")
               (if (= 4 (logand 4 (dt:g 70 d))) " KHOA" "")
               (if (= 0 (dt:g 290 d)) " KHONG_IN" ""))))

  (w "\n== KIEU CHU (TEXT STYLE) ==")
  (foreach x (dt:tbl "STYLE")
    (if (/= "" (dt:g 2 x))
      (w (strcat (dt:q (dt:g 2 x)) (dt:kv "font" (dt:g 3 x) nil) (dt:kv "bigfont" (dt:g 4 x) "")
                 (dt:kv "h" (dt:g 40 x) 0.0) (dt:kv "rong" (dt:g 41 x) 1.0) (dt:ang "nghieng" (dt:g 50 x))))))

  (w "\n== KIEU KICH THUOC (DIMSTYLE) ==")
  (foreach x (dt:tbl "DIMSTYLE")
    (w (strcat (dt:q (dt:g 2 x)) (dt:kv "DIMSCALE" (dt:g 40 x) nil) (dt:kv "DIMTXT" (dt:g 140 x) nil)
               (dt:kv "DIMASZ" (dt:g 41 x) nil) (dt:kv "DIMLFAC" (dt:g 144 x) nil) (dt:kv "DIMDEC" (dt:g 271 x) nil))))

  (w "\n== KIEU DUONG (LINETYPE) ==")
  (foreach x (dt:tbl "LTYPE")
    (w (strcat (dt:q (dt:g 2 x)) " " (dt:g 3 x))))

  (if (setq x (dt:tbl "UCS"))
    (progn
      (w "\n== UCS DA LUU ==")
      (foreach u x
        (w (strcat (dt:q (dt:g 2 u)) (dt:kv "goc" (dt:g 10 u) nil) (dt:kv "truc_x" (dt:g 11 u) nil)
                   (dt:kv "truc_y" (dt:g 12 u) nil))))))

  (if (setq x (dictsearch (namedobjdict) "ACAD_GROUP"))
    (if (assoc 3 x)
      (progn
        (w "\n== GROUP ==")
        (foreach p x
          (cond ((= (car p) 3) (setq d (cdr p)))
                ((and d (member (car p) '(350 360)))
                 (w (strcat (dt:q d) ": "
                            (apply 'strcat (mapcar '(lambda (e) (strcat (dt:val e) " ")) (dt:all 340 (entget (cdr p)))))))
                 (setq d nil)))))))

  (w "\n== DINH NGHIA BLOCK ==")
  (foreach x (dt:tbl "BLOCK")
    (setq r (dt:g 2 x))
    (cond
      ((= 4 (logand 4 (dt:g 70 x))) (w (strcat "\n-- XREF " (dt:q r) (dt:kv "file" (dt:g 1 x) nil))))
      ;; block an danh: *D kich thuoc, *T bang -> da the hien o doi tuong; *U cua block dong -> xem block goc
      ((and (wcmatch r "`**") (or (not (wcmatch r "`*U*")) (/= r (dt:blkname r)))))
      (T (dt:wblock r x))))

  (foreach x (dt:layouts)
    (setq d (dt:dump (caddr x) (cadr x)) total (+ total (car d)))
    (w (strcat "\n== KHONG GIAN: " (cadr x) " =="))
    (if (> (car x) 0)
      (progn
        (setq r (nth 3 x))
        (w (strcat "Kho giay: " (dt:q (dt:g 4 r)) " " (dt:n (dt:g 44 r)) "x" (dt:n (dt:g 45 r)) "mm   May in: "
                   (dt:q (dt:g 2 r)) "   Ti le in: " (dt:n (dt:g 142 r)) ":" (dt:n (dt:g 143 r))
                   "   Bang net in: " (dt:q (dt:g 7 r))))))
    (w (cadr d))
    (w "")
    (foreach s (caddr d) (w s))))

(defun dt:wblock (nm x / d)
  (setq d (dt:dump nm nil) total (+ total (car d)))
  (w (strcat "\n-- BLOCK " (dt:q nm) " goc=" (dt:p (dt:g 10 x))))
  (w (cadr d))
  (foreach s (caddr d) (w s)))

;; Chay 1 file lisp ve ("me ve") an toan qua MCP: tat OSNAP (OSNAP lam lech toa do truyen
;; qua command), bat loi (loi khong bat se lam dung worker cua autocad-mcp).
;; Loi, hoac con lenh cho nhap -> hoan tac ca me. Tra ve "OK..." hoac "LOI...".
;; Dong cuoi cua file ve phai la mot gia tri khac nil, vd "xong".
(defun dt:run (path / dt:os dt:ce dt:res dt:msg dt:last)
  (setq dt:os (getvar "OSMODE") dt:ce (getvar "CMDECHO") dt:last (entlast))
  (setvar "OSMODE" 0)
  (setvar "CMDECHO" 0)
  (if (= 8 (logand 8 (getvar "UNDOCTL"))) (command "_.UNDO" "_E"))    ; nhom undo con mo se chan viec hoan tac
  (command "_.UNDO" "_BE")
  (setq dt:res (vl-catch-all-apply 'load (list path)))
  (cond
    ((vl-catch-all-error-p dt:res) (setq dt:msg (vl-catch-all-error-message dt:res)))
    ;; sau (command ...) AutoLISP nuot loi, load chi tra ve nil -> nil phai coi la hong
    ((null dt:res) (setq dt:msg "me dung giua chung vi loi lisp, hoac dong cuoi file tra ve nil (phai ket thuc bang \"xong\")")))
  (while (= 1 (logand 1 (getvar "CMDACTIVE")))
    (if (null dt:msg) (setq dt:msg "con lenh dang cho nhap (thieu tham so trong command)"))
    (command))
  (command "_.UNDO" "_E")
  (if dt:msg (command "_.UNDO" 1))
  (setvar "OSMODE" dt:os)
  (setvar "CMDECHO" dt:ce)
  (if dt:msg
    (strcat (if (equal dt:last (entlast)) "LOI (da hoan tac ca me): " "LOI (CHUA hoan tac het, phai doc lai ban ve): ") dt:msg)
    (strcat "OK me ve: " (vl-princ-to-string dt:res))))

(defun c:DWG2TXT (/ path)
  (setq path (strcat (getvar "DWGPREFIX") (vl-filename-base (getvar "DWGNAME")) "_dwg.txt"))
  (princ (strcat "\n" (dt:export path)))
  (princ))

(princ "\nDWGTXT v1.0: go DWG2TXT de xuat toan bo ban ve ra file text.")
(princ)
