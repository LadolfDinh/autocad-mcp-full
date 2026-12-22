---
name: ve-autocad
description: Quy trình đọc và vẽ bản vẽ AutoCAD theo vòng lặp đọc - vẽ - đọc lại - kiểm tra - sửa, dùng MCP autocad-mcp và DWGTXT.lsp. Dùng khi người dùng muốn vẽ, sửa, bổ sung, kiểm tra hoặc mô tả nội dung một file DWG, kể cả khi họ chỉ nói "vẽ cho tôi…", "đọc bản vẽ này", "sửa bản vẽ".
---

# Vẽ AutoCAD theo vòng lặp có kiểm tra

Nguyên tắc: **không tin kết quả trả về của lệnh vẽ, chỉ tin bản text đọc lại từ bản vẽ.**
`ok:true` không có nghĩa là hình đúng.

Các công cụ: MCP `autocad-mcp` (tool `system`, `drawing`, `entity`, `layer`, `block`,
`annotation`, `view`) và `REPO/tools/DWGTXT.lsp` (`REPO` là thư mục gốc của repo autocad-mcp-full, xem bước 2), có 2 hàm:

- `(dt:export "file.txt")`: ghi toàn bộ bản vẽ ra text, mỗi đối tượng 1 dòng, bắt đầu bằng `[HANDLE]`.
- `(dt:run "me.lsp")`: chạy một mẻ vẽ. Nó tắt OSNAP, bắt lỗi, và hoàn tác cả mẻ nếu lỗi.

`entity list` và `entity get` của MCP chỉ trả về loại, handle, layer (và toạ độ của LINE,
CIRCLE). Đừng dùng chúng để đọc bản vẽ.

## 1. Chốt yêu cầu

Viết yêu cầu thành danh sách **kiểm tra được bằng số**: kích thước, toạ độ hoặc quan hệ, layer,
nội dung chữ, tỉ lệ in. Ví dụ: "tường ngoài là polyline kín 4000x3000 trên layer TUONG".
Thiếu thông tin làm thay đổi hình thì hỏi người dùng. Thiếu chi tiết nhỏ thì tự chọn và ghi lại.

## 2. Mở bản vẽ

Tìm hai đường dẫn sau **một lần** ở đầu phiên, viết bằng dấu `/`:

- `REPO`: gọi tool `system`, `operation: "runtime"`. Trường `module` có dạng
  `REPO/src/autocad_mcp/server.py`; bỏ phần đuôi đó là ra `REPO`. Nếu không có
  `REPO/tools/DWGTXT.lsp` thì MCP đang chạy từ repo khác: báo người dùng đăng ký lại MCP theo README.
- `ACAD` và file mẫu, bằng PowerShell:

  ```powershell
  Get-ChildItem "$env:ProgramFiles\Autodesk\AutoCAD*\acad.exe","$env:ProgramFiles\Autodesk\AutoCAD LT*\acadlt.exe" -ErrorAction SilentlyContinue | % FullName
  Get-ChildItem "$env:LOCALAPPDATA\Autodesk\AutoCAD*\R*\*\Template\*iso.dwt" -ErrorAction SilentlyContinue | % FullName
  ```

  Có nhiều phiên bản thì lấy bản mới nhất, và file mẫu `acadiso.dwt` (bản LT: `acadltiso.dwt`) của
  **cùng phiên bản** đó. Không thấy gì thì hỏi người dùng AutoCAD cài ở đâu, đừng đoán.

Tạo thư mục làm việc `W = C:/temp/ve-autocad/<tên>-<yyyymmdd-hhmm>`.

- **Bản vẽ có sẵn**: chép một bản dự phòng vào W trước. Bước đóng job sẽ lưu đè file DWG.
- **Bản vẽ mới**: chép file mẫu vừa tìm được thành `<tên>.dwg`. Không dùng `drawing create`: lệnh đó **xoá sạch** bản vẽ đang mở.

Mở bằng tool `system`, `operation: "job"`:

1. `{"action":"launch","drawing":"<dwg>","ipc_dir":"W/ipc","executable":"<ACAD>"}`
   (`ipc_dir` phải là thư mục chưa tồn tại, file DWG không được đang mở).
2. Chờ khoảng 30 đến 60 giây, rồi `{"action":"attach","path":"W/ipc/job.json"}`. Chưa được thì xem
   `{"action":"observe",...}`: thường do hộp thoại (thiếu font...) đang chờ người dùng bấm.
   Không launch lần hai.

- `DWG_FORMAT_NOT_QUALIFIED`: DWG đời cũ hơn 2010. Nhờ người dùng Save As sang định dạng 2018.
- Bản vẽ đang mở trong AutoCAD của người dùng: `system`, `operation: "worker"`,
  `{"action":"prepare","drawing":"<dwg>"}`, rồi nhờ họ gõ `SCRIPT` và chọn file `.scr` trả về.

## 3. Đọc lần đầu

`system`, `operation: "execute_lisp"`:

```lisp
(load "REPO/tools/DWGTXT.lsp") (dt:export "W/v0.txt")
```

File có thể dài hàng chục MB, nên **không đọc cả file**. Đọc phần đầu (cách đọc, đơn vị, layer, kiểu chữ,
kiểu kích thước), rồi các dòng `== KHONG GIAN` và 5 dòng tổng kết sau đó, rồi `grep` theo layer,
loại hoặc chữ cần biết.

Nắm trước khi vẽ: đơn vị, khung bao hiện có, layer và style nào **đã có để dùng lại**, cỡ chữ
đang dùng, có dòng `CHU Y: dang dung UCS khac World` hay không (nếu có thì `(command "_.UCS" "_W")`
trong mẻ vẽ).

## 4. Vòng lặp vẽ và kiểm tra

Lặp cho đến khi mọi mục ở bước 1 đạt:

**a. Vẽ một mẻ nhỏ** (một nhóm việc, khoảng 5 đến 30 đối tượng). Viết file `W/me<N>.lsp` (UTF-8), dòng cuối
là `"xong"`. Đặt layer rõ ràng trước khi vẽ. Vẽ và đọc lại trong **một** lệnh gọi:

```lisp
(strcat (dt:run "W/me1.lsp") " | " (dt:export "W/v1.txt"))
```

**b. So sánh** `diff W/v<N-1>.txt W/v<N>.txt`, rồi kiểm từng điểm:

- Chỉ có những thay đổi đã định; không có dòng cũ nào bị mất hoặc đổi ngoài ý muốn.
- Toạ độ, `dai`, `dientich`, `do` (kích thước) đúng số yêu cầu. Đường cần kín thì ghi `KIN`,
  hai đầu cần nối thì trùng toạ độ.
- Đúng layer, màu, kiểu đường, style; nội dung chữ đúng, đủ dấu.
- Cỡ chữ và kích thước đọc được ở tỉ lệ in (chữ 2.5 mm trên giấy với tỉ lệ 1:100 là `h=250`;
  kích thước thì xem `DIMSCALE`).
- Các `bbox` của chữ không đè lên nhau hay đè lên hình.
- Không có `LOI_DOC`.

**c. Nhìn ảnh** khi mẻ có chữ, kích thước, hatch hoặc bố cục: `view zoom_extents` (hoặc `zoom_window`),
rồi `view get_screenshot`. Ảnh để bắt lỗi thẩm mỹ, số liệu thì lấy từ text.

**d. Sửa** đúng đối tượng theo handle: `(entmod ...)`, `(entdel (handent "2D8"))`, hoặc tool `entity`.
Rồi quay lại a. Bản vừa đọc trở thành mốc so sánh kế tiếp.

Cùng một lỗi sửa 3 lần không được thì dừng, báo người dùng lỗi gì và đã thử những gì.

## 5. Kết thúc

Đọc lại lần cuối, so với `v0.txt`, đối chiếu từng mục ở bước 1. Báo cáo: mục nào đạt (kèm số đọc
được), mục nào chưa, những gì đã tự chọn, đường dẫn file DWG. Lưu bằng `drawing save`, hoặc
`system job {"action":"close",...}` để lưu và đóng AutoCAD.

## Bẫy đã gặp

- **Lỗi Lisp không được bắt làm dừng worker** (`WORKER_NOT_RUNNING`). Luôn vẽ qua `dt:run`.
  Nếu worker đã dừng: AutoCAD còn mở thì dùng `worker prepare` ở bước 2.
- Sau `(command ...)`, AutoLISP nuốt lỗi: `load` chỉ trả về `nil` và mẻ dừng giữa chừng. `dt:run` coi
  `nil` là hỏng, vì vậy file phải kết thúc bằng `"xong"`.
- `dt:run` báo `CHUA hoan tac het`: đọc lại bản vẽ, xoá phần thừa theo handle. `drawing undo` không
  đáng tin cho việc này.
- Các tool `create_*` của MCP không tắt OSNAP, nên điểm có thể bị hút sang đối tượng gần đó. Tham số
  `layer` của chúng cũng đổi luôn layer hiện hành cho các lệnh sau. Ưu tiên `dt:run`.
- Hết giờ (timeout) thì **không gửi lại lệnh vẽ**. Đọc lại bản vẽ xem lệnh đã chạy chưa.
