# VoiceBridge – máy phiên dịch Việt → Anh trên Basys 3

Giữ nút **BTNU** trên board Basys 3, nói một câu tiếng Việt, rồi nhả nút. Máy tính nhận dạng giọng nói, dịch sang tiếng Anh, **hiện chữ lên màn hình LCD** và **đọc to ra loa**.

![Tổng quan](docs/overview.svg)

> 📌 **Đây chỉ là giải pháp tham khảo.** Bản này vẫn còn một số khuyết điểm (xem [mục 8](#8-giới-hạn-đã-biết)). Mỗi nhóm cần **tự phát triển sản phẩm của mình**: cải tiến, thay đổi cách làm, không chỉ làm lại y nguyên.

Tài liệu này viết cho người **chưa từng dùng FPGA**. Bạn chỉ cần làm lần lượt từ trên xuống dưới.

## Giới thiệu: dự án giải bài toán dịch như thế nào

**Bài toán.** Bạn nói một câu tiếng Việt và muốn người đối diện đọc hoặc nghe ngay câu tương đương bằng tiếng Anh, không cần cầm điện thoại hay gõ chữ. Dịch tiếng nói gồm ba việc nối tiếp nhau: *nghe* (giọng nói → chữ), *dịch* (chữ Việt → chữ Anh) và *nói* (chữ Anh → giọng đọc). Dự án này làm cả ba việc đó, và dùng board FPGA làm "đầu vào, đầu ra" vật lý của thiết bị.

> **Hướng dịch hiện tại là Việt → Anh.** Chiều Anh → Việt **chưa được hỗ trợ sẵn**. Muốn làm cần đổi ngôn ngữ nhận dạng giọng nói, chiều dịch và giọng đọc trong `pc/` (xem [mục 9](#9-dành-cho-người-muốn-sửa-code)). Phần mạch FPGA không phụ thuộc ngôn ngữ nên không phải sửa.

**Cách giải: chia việc cho hai bên, mỗi bên làm phần nó giỏi.**

| Bước | Ai làm | Cách làm |
|---|---|---|
| 1. Thu âm | **FPGA** | Micro INMP441 gửi âm thanh số theo chuẩn I2S. FPGA đọc từng mẫu theo đúng nhịp xung (khoảng 15,9 nghìn mẫu mỗi giây), khuếch đại và nén về 14 bit. Khâu này cần đúng thời gian đến từng micro-giây, nên làm bằng mạch số thay vì phần mềm |
| 2. Truyền | **FPGA → máy tính** | Khi nhả BTNU, board gửi toàn bộ đoạn thu qua cáp USB (UART 1 Mbit/s) |
| 3. Nghe | **Máy tính** | Chuyển giọng nói thành chữ tiếng Việt bằng dịch vụ **Google Web Speech** |
| 4. Dịch | **Máy tính** | Dịch chữ Việt sang chữ Anh bằng dịch vụ **MyMemory** (qua Internet) |
| 5. Hiển thị | **Máy tính → FPGA → LCD** | Máy gửi câu tiếng Anh xuống board; FPGA điều khiển màn hình LCD1602 qua I2C và chia câu dài thành nhiều trang |
| 6. Nói | **Máy tính → FPGA → loa** | Máy đọc câu tiếng Anh bằng giọng Windows, gửi từng mẫu âm thanh xuống board; FPGA lưu vào bộ đệm 32 KB và gửi sang mạch khuếch đại MAX98357A bằng I2S |

Máy tính đảm nhận các khâu nặng về tính toán và cần dữ liệu ngôn ngữ (nhận dạng, dịch, đọc). FPGA đảm nhận các khâu cần đúng thời gian (thu mẫu, chạy LCD, phát mẫu ra loa). Hai bên nói chuyện với nhau bằng một giao thức nhỏ trên cổng USB (mô tả ở [mục 9](#9-dành-cho-người-muốn-sửa-code)).

**Phần dịch có thể thay được.** Chất lượng nhận dạng và dịch phụ thuộc vào dịch vụ miễn phí đang dùng nên còn hạn chế. Phần dịch nằm riêng trong `pc/translate.py`, nhóm có thể đổi sang dịch vụ hoặc mô hình khác mà không phải đụng tới mạch FPGA.

| Thư mục | Nội dung |
|---|---|
| [`fpga/`](fpga) | Mã nguồn Verilog, script biên dịch và nạp. File nạp `fpga/bitstream/voicebridge_full.bit` do `build.bat` tạo ra |
| [`pc/`](pc) | Chương trình Python chạy trên máy tính Windows: nhận âm thanh, nhận dạng, dịch, đọc |
| [`docs/`](docs) | Các hình minh hoạ trong hướng dẫn này |

## Mục lục

1. [Danh sách thiết bị](#1-danh-sách-thiết-bị)
2. [Cài phần mềm](#2-cài-phần-mềm)
3. [Đi dây phần cứng](#3-đi-dây-phần-cứng)
4. [Nạp chương trình vào Basys 3](#4-nạp-chương-trình-vào-basys-3)
5. [Chạy chương trình trên máy tính](#5-chạy-chương-trình-trên-máy-tính)
6. [Cách dùng và ý nghĩa đèn LED](#6-cách-dùng-và-ý-nghĩa-đèn-led)
7. [Xử lý lỗi thường gặp](#7-xử-lý-lỗi-thường-gặp)
8. [Giới hạn đã biết](#8-giới-hạn-đã-biết)
9. [Dành cho người muốn sửa code](#9-dành-cho-người-muốn-sửa-code)

---

## 1. Danh sách thiết bị

### Phần cứng (cho một bộ)

Theo danh sách vật tư của cuộc thi:

| # | Thiết bị | Số lượng | Ghi chú |
|---|---|---|---|
| 1 | Board **Digilent Basys 3** (FPGA Artix-7 `xc7a35t`) | 1 | |
| 2 | Cáp **micro-USB** loại truyền được dữ liệu | 1 | Cáp chỉ sạc sẽ không dùng được |
| 3 | Micro **INMP441** (I2S) | 1 | Mô-đun tròn, **phải hàn hàng chân** |
| 4 | Mạch khuếch đại **MAX98357A** (I2S, Class D) | 1 | **Phải hàn hàng 7 chân và cọc vít loa** |
| 5 | Màn hình **LCD1602** | 1 | Loại 3,3–5 V |
| 6 | Mô-đun **I2C cho LCD1602** | 1 | Hàn vào sau lưng LCD. Địa chỉ `0x27` hoặc `0x3F` đều được |
| 7 | **Mạch chuyển mức 3,3/5 V** 4 kênh | 1 | Dùng cho LCD khi cấp 5 V |

### Cần thêm, chưa có trong bảng mua sắm

| Thiết bị | Số lượng | Ghi chú |
|---|---|---|
| **Loa 4–8 Ω** | 1 | **Bắt buộc**, mạch khuếch đại không kèm loa |
| Dây cắm **đực–cái** | 15 | 6 cho mic, 5 cho mạch loa, 4 cho LCD. Cổng Pmod của Basys 3 là **lỗ cắm** nên đầu phía board phải là đầu đực |
| Dây cắm **đực–đực** | 6 | Chỉ khi dùng mạch chuyển mức |
| Nguồn **+5 V** và breadboard | 1 | Chỉ khi dùng mạch chuyển mức, ví dụ bộ trainer **PB-503A** |
| Mỏ hàn, thiếc | 1 | Để hàn chân các mô-đun |

### Máy tính

- Windows 10 hoặc 11, có Internet (cần cho nhận dạng giọng nói và dịch).
- Một cổng USB trống.

> **Không còn cần** transistor, điện trở và mạch loa tự cắm của bản trước. Mạch MAX98357A thay toàn bộ phần đó.

---

## 2. Cài phần mềm

Bạn cần hai thứ: **Vivado** (để nạp chương trình vào board) và **Python** (để chạy phần xử lý trên máy tính).

### 2.1. Vivado

Vivado là phần mềm miễn phí của AMD/Xilinx. Phiên bản đã được thử là **2025.2**; các phiên bản gần đó cũng được.

1. Vào trang tải của AMD và tìm **Vivado ML Standard** (bản miễn phí, không cần giấy phép): <https://www.amd.com/en/products/software/adaptive-socs-and-fpgas/vivado.html>. Bạn cần tạo tài khoản AMD (miễn phí).
2. Tải bộ cài (**Windows Self Extracting Web Installer** gọn nhất) và chạy.
3. Khi hỏi sản phẩm, chọn **Vivado**, rồi chọn bản **Vivado ML Standard**.
4. Ở bước chọn thiết bị, **chỉ tick `Artix-7`** để tiết kiệm dung lượng. Basys 3 dùng Artix-7. Dung lượng sau khi cài vẫn lên tới vài chục GB, nên hãy chuẩn bị ổ đĩa trống và thời gian tải.
5. Tick **Install Cable Drivers** (cài driver cáp) khi được hỏi. Không có driver này, Vivado sẽ không thấy board.
6. Cài xong, **khởi động lại máy** nếu trình cài yêu cầu.

Các script trong dự án tự tìm Vivado ở những chỗ thông dụng (`C:\AMDDesignTools\...`, `C:\Xilinx\...`, `C:\AMD\...`). Nếu bạn cài ở chỗ khác, đặt biến môi trường `VIVADO_BAT` trỏ tới file `vivado.bat`, ví dụ:

```powershell
$env:VIVADO_BAT = "D:\Tools\Vivado\2025.2\bin\vivado.bat"
```

### 2.2. Python

Cần **Python 3.12** (các bản khác chưa được thử). Cách nhanh nhất, mở **PowerShell** và gõ:

```powershell
winget install --id Python.Python.3.12 -e
```

Sau khi cài xong, **đóng cửa sổ PowerShell và mở lại** để Windows nhận Python. Kiểm tra:

```powershell
py -3.12 --version
```

Nếu in ra `Python 3.12.x` là thành công. Nếu không dùng được `winget`, tải bộ cài tại <https://www.python.org/downloads/> và **tick ô "Add python.exe to PATH"** trước khi bấm Install.

### 2.3. Tải dự án

Nếu có Git: `git clone <địa-chỉ-repo-này>`. Nếu không, bấm **Code → Download ZIP** trên GitHub, rồi giải nén ra một thư mục. Nên chọn đường dẫn **không có dấu tiếng Việt**, ví dụ `C:\VoiceBridge`.

> Các lệnh bên dưới đều chạy từ thư mục gốc của dự án. Trong PowerShell, gõ `cd C:\VoiceBridge` (đổi thành đường dẫn của bạn). Bạn cũng có thể **bấm đúp** vào các file `.bat` trong Explorer.

---

## 3. Đi dây phần cứng

> ⚠️ **Rút cáp USB khỏi Basys 3 và tắt nguồn 5 V trước khi đấu dây.** Chỉ cấp điện khi đã kiểm tra xong.

![Sơ đồ đi dây toàn bộ](docs/wiring.svg)

### 3.1. Cách đọc cổng Pmod (JA, JB, JC) trên Basys 3

Mỗi cổng có **12 lỗ xếp thành 2 hàng**. Dự án chỉ dùng **hàng trên, chân 1 đến 6**.

![Cách đọc cổng Pmod](docs/pmod-guide.svg)

Ba điều cần nhớ:

1. **Hàng trên** (xa mặt board hơn) là chân 1–6. **Hàng dưới** (sát mặt board) là chân 7–12, **không dùng**.
2. Nhìn thẳng vào lỗ cắm, **chân 1 nằm ở góc trên bên phải**. Hai chân tận cùng bên trái là **5 = GND** và **6 = 3V3**.
3. Nhìn từ trên xuống, chiều đếm ở hai cạnh board **ngược nhau**: cổng **JA** có chân 1 ở đầu **gần công tắc gạt**, còn **JB, JC** có chân 1 ở đầu **gần cổng USB**. Trên board có in số `1`, `GND`, `3V3` cạnh mỗi cổng để đối chiếu.

> ⚠️ Chân Pmod chỉ chịu **3,3 V**. **Không bao giờ** đưa 5 V vào bất kỳ chân nào của Basys 3.

### 3.2. Micro INMP441 → cổng JA

![Nối micro](docs/mic.svg)

| Chân trên mic | Nối vào | Chân FPGA |
|---|---|---|
| SCK | JA1 | J1 |
| WS | JA2 | L2 |
| SD | JA3 | J2 |
| L/R | JA4 | G2 |
| GND | JA5 | GND |
| VDD | JA6 | 3V3 |

### 3.3. Loa: MAX98357A → cổng JC

Thứ tự chân trên mô-đun khớp với thứ tự lỗ trên JC, nên 5 dây chạy song song, không chéo nhau.

![Nối mạch loa](docs/speaker.svg)

| Chân trên MAX98357A | Nối vào | Chân FPGA |
|---|---|---|
| LRC | JC1 | K17 |
| BCLK | JC2 | M18 |
| DIN | JC3 | N17 |
| GAIN | **để trống** | |
| SD | **để trống** | |
| GND | JC5 | GND |
| Vin | JC6 | 3V3 |

Hai dây loa vặn vào **cọc vít** của mô-đun. **Không nối dây loa nào vào GND.** Nếu dùng loa gắn sẵn trên bộ trainer, hãy đo thông mạch trước để chắc rằng không cực nào đã nối sẵn với GND.

> **Muốn to hơn:** chuyển dây `Vin` từ JC6 sang nguồn **+5 V ngoài** (vẫn giữ dây GND ở JC5, và nối GND của nguồn 5 V chung với nó). Hoặc nối chân `GAIN` xuống GND để tăng độ lợi từ 9 dB lên 12 dB. To quá thì tiếng sẽ rè.

### 3.4. LCD1602 → cổng JB

![Nối LCD](docs/lcd.svg)

**Cách 1: LCD chạy 5 V, qua mạch chuyển mức** (chữ rõ hơn). Cắm mạch chuyển mức lên breadboard.

| Từ | Đến | Loại dây |
|---|---|---|
| JB1 (A14) | LV1 | đực–đực |
| JB2 (A16) | LV2 | đực–đực |
| JB6 (3V3) | LV | đực–đực |
| JB5 (GND) | GND phía LV | đực–đực |
| HV1 | LCD **SCL** | đực–cái |
| HV2 | LCD **SDA** | đực–cái |
| Ray +5 V | HV | đực–đực |
| Ray +5 V | LCD **VCC** | đực–cái |
| Ray GND | GND phía HV | đực–đực |
| Ray GND | LCD **GND** | đực–cái |

> Trên PB-503A, dùng đúng ray **+5V** và **GND**, **không** dùng `+V` / `−V` (hai ray này chỉnh được tới 15 V).

**Cách 2: không có nguồn 5 V.** Bỏ mạch chuyển mức, nối thẳng 4 dây đực–cái: SCL → JB1, SDA → JB2, GND → JB5, VCC → JB6. Bản trước của dự án đã chạy tốt theo cách này.

Hãy nối theo **tên chân in trên mô-đun**, không theo vị trí trong hình.

### 3.5. Kiểm tra trước khi cấp điện

- [ ] Mọi dây ở Basys 3 đều cắm vào **hàng lỗ trên**.
- [ ] Mic: VDD vào **JA6 (3V3)**, GND vào **JA5**.
- [ ] Mạch loa: LRC→JC1, BCLK→JC2, DIN→JC3, GND→JC5, Vin→JC6. JC4 để trống.
- [ ] Hai dây loa chỉ nằm ở cọc vít.
- [ ] LCD cấp 5 V thì SCL/SDA **đi qua mạch chuyển mức**, không cắm thẳng vào JB.
- [ ] Không có dây 5 V nào chạm vào chân của Basys 3.

Khi xong, cắm cáp USB vào Basys 3 rồi bật nguồn 5 V. Nếu thấy chip nóng, có mùi khét hoặc đèn nguồn tắt, **rút điện ngay** và kiểm tra lại dây.

---

## 4. Nạp chương trình vào Basys 3

File bitstream nằm ở **`fpga/bitstream/voicebridge_full.bit`**. Nếu thư mục đã có file này thì nạp luôn. **Nếu chưa có** (hoặc bạn vừa sửa code), hãy biên dịch trước bằng `fpga\build.bat` (xem cuối mục này). Bitstream **mất khi tắt điện board**, vì vậy mỗi lần cắm lại USB bạn cần nạp lại.

> ⚠️ **Đừng dùng file `.bit` của bản mạch transistor** cho cách đi dây mới: chân loa đã đổi nên loa sẽ im. Phải biên dịch lại.

### Chuẩn bị

1. Cắm cáp USB vào cổng **PROG/UART** của Basys 3, bật công tắc nguồn của board (công tắc ở góc, cạnh cổng USB).
2. Đèn nguồn của board sáng. Windows sẽ nhận hai thiết bị USB mới (cổng COM).
3. Nếu bạn từng đổi jumper **JP1** (chọn chế độ nạp, in chữ `JP1` trên board), hãy để nó ở vị trí **JTAG**. Nạp bằng cách này chỉ ghi vào bộ nhớ tạm của FPGA, không ghi đè flash.
4. **Đóng cửa sổ Vivado khác đang mở Hardware Manager** (nếu có). Hai chương trình không dùng chung được cổng JTAG.

### Cách A – bằng lệnh (khuyến nghị)

Mở PowerShell tại thư mục gốc của dự án:

```powershell
cd fpga
.\program.bat
```

Kết quả mong đợi: có dòng `SUCCESS: programmed ...` rồi `[OK] Xong.` và board bắt đầu chạy. Muốn chỉ kiểm tra xem board đã được nhận chưa mà **không nạp**:

```powershell
.\program.bat check
```

### Cách B – bằng giao diện Vivado (GUI)

1. Mở **Vivado**, ở màn hình chào chọn **Open Hardware Manager** (trong khung *Tasks*).
2. Bấm **Open target** → **Auto Connect**. Vivado sẽ hiện thiết bị `xc7a35t_0`.
3. Chuột phải vào `xc7a35t_0` → **Program Device...**
4. Ô *Bitstream file*, bấm **...** và chọn `fpga\bitstream\voicebridge_full.bit`.
5. Bấm **Program**. Khi thanh tiến trình chạy xong, board đã được nạp.

> Nếu không thấy `xc7a35t_0`: xem phần [xử lý lỗi](#7-xử-lý-lỗi-thường-gặp).

### Biên dịch từ mã nguồn

Cần khi chưa có file `.bit`, hoặc sau khi sửa file trong `fpga/src/` hay `fpga/constraints/`. Mất khoảng vài phút:

```powershell
cd fpga
.\build.bat
```

File mới sẽ nằm ở `fpga\bitstream\voicebridge_full.bit` (báo cáo thời gian ở `fpga\build\timing.rpt`). Muốn chạy mô phỏng kiểm tra toàn hệ thống trước khi biên dịch: `fpga\sim\run_sim.bat`. Kết quả đúng là dòng `TEST PASSED`.

---

## 5. Chạy chương trình trên máy tính

### 5.1. Cài một lần

```powershell
cd pc
.\install.bat
```

Script sẽ tạo môi trường riêng `pc\.venv`, cài các thư viện trong `requirements.txt`, rồi tự chạy bước kiểm tra. Kết quả đúng là các dòng `OK`. Bước kiểm tra sẽ báo `FAIL` ở mục *Basys 3* nếu board chưa cắm hoặc chưa bật; hãy cắm board rồi chạy lại ở bước sau.

### 5.2. Kiểm tra máy đã sẵn sàng chưa

```powershell
.\check.bat
```

Danh sách kiểm tra gồm: Python 3.12, các thư viện, **cổng COM của Basys 3** (tự tìm), giọng đọc tiếng Anh của Windows, kết nối Internet tới dịch vụ dịch và nhận dạng giọng nói. Mục nào `FAIL`, đọc [xử lý lỗi](#7-xử-lý-lỗi-thường-gặp).

### 5.3. Chạy

Làm theo thứ tự: **nạp bitstream (mục 4) → chạy chương trình**:

```powershell
.\run.bat
```

Màn hình sẽ in cổng COM tìm được và chờ. Bây giờ **giữ BTNU trên board, nói tiếng Việt, rồi nhả nút**. Dừng chương trình bằng **Ctrl+C**.

### 5.4. Các tuỳ chọn

| Lệnh | Tác dụng |
|---|---|
| `.\run.bat --say "Hello world"` | Thử loa: đọc câu tiếng Anh này ra loa, không cần micro |
| `.\run.bat --mute` | Chỉ hiện chữ lên LCD, không phát ra loa |
| `.\run.bat --boost 4` | Tăng độ lớn tiếng (từ 1 đến 5, mặc định 1). Trên 1 là cắt đỉnh sóng, số càng cao càng rè |
| `.\run.bat --port COM5` | Chỉ định cổng COM nếu tự tìm không đúng |
| `.\run.bat --wav duong_dan.wav` | Dịch một file WAV thay vì dùng board |
| `.\run.bat --check` | Giống `check.bat` |

> Chỉ **một chương trình** được dùng cổng COM của board tại một thời điểm. Hãy đóng các cửa sổ khác đang mở cổng này (PuTTY, Arduino Serial Monitor, một cửa sổ `run.bat` cũ...).

---

## 6. Cách dùng và ý nghĩa đèn LED

| Thao tác | Kết quả |
|---|---|
| Giữ **BTNU** (nút trên) | Board thu âm từ micro |
| Nhả **BTNU** | Gửi âm thanh về máy tính; sau vài giây LCD hiện câu tiếng Anh, loa đọc câu đó |
| **BTNC** (nút giữa) | Đặt lại (reset) |
| **SW0, SW1** | Âm lượng loa. Cả hai gạt xuống: nhỏ nhất. Cả hai gạt lên: to nhất (nếu rè thì hạ bớt một nấc) |

| Đèn | Ý nghĩa |
|---|---|
| LD0 | Đang thu âm |
| LD1 | Đang chờ máy tính trả lời |
| LD2 | Đã tìm thấy màn hình LCD |
| LD3 | Đã nhận chữ từ máy tính và hiển thị xong |
| LD4 | Loa đang phát |
| LD8–LD15 | Mức âm thanh từ micro (nói càng to, càng nhiều đèn sáng) |

---

## 7. Xử lý lỗi thường gặp

| Hiện tượng | Nguyên nhân và cách xử lý |
|---|---|
| `[LOI] Khong tim thay Vivado` khi chạy `.bat` | Chưa cài Vivado, hoặc cài ở chỗ khác. Đặt biến `VIVADO_BAT` như ở [mục 2.1](#21-vivado) |
| `'.\build.bat' is not recognized` / `build.bat is not recognized` | Bạn đang đứng sai thư mục. `cd fpga` (hoặc `cd pc`) trước, và gõ có `.\` ở đầu |
| Vivado không thấy board (không có `xc7a35t_0`) | Kiểm tra cáp USB là cáp **dữ liệu** (không phải cáp chỉ sạc), cắm vào cổng **PROG**, công tắc nguồn của board đã bật, **đã cài Cable Drivers** ở mục 2.1. Thử cổng USB khác |
| `Target(s) ... may be locked by another hw_server` / `no active target` | Một chương trình khác đang giữ cổng JTAG, thường là một cửa sổ Vivado mở sẵn Hardware Manager. Đóng cửa sổ đó (hoặc chọn **Disconnect/Close Hardware Manager**) rồi chạy lại. Nếu vẫn lỗi, rút và cắm lại cáp USB |
| `Basys 3 not found` / `Serial ports seen: none` | Board chưa cắm USB hoặc chưa bật nguồn. Cắm vào, bật công tắc, chạy lại. Nếu vẫn không thấy cổng COM, mở **Device Manager → Ports (COM & LPT)** xem có `USB Serial Port` hay không; nếu không, cài driver FTDI |
| `PermissionError(13, 'Access is denied')` trên cổng COM | Một chương trình khác đang mở cổng. Đóng PuTTY, Serial Monitor, cửa sổ Python cũ rồi chạy lại. Nếu cần, rút USB và cắm lại |
| LCD sáng nền nhưng không có chữ | Vặn **biến trở** (chiết áp) phía sau mô-đun LCD để chỉnh độ tương phản. Kiểm tra SCL/SDA không bị nhầm chỗ. LD2 phải sáng; nếu không sáng nghĩa là board không thấy LCD |
| LD2 không sáng | Chưa nối được với LCD. Kiểm tra theo mục 3.4. Nếu dùng mạch chuyển mức: LV có 3V3, HV có 5 V, GND nối chung, SCL/SDA không tráo nhau |
| Mức đèn LD8–15 không đổi khi nói | Kiểm tra 6 dây micro. Dây **L/R phải nối JA4**, VDD vào **JA6 (3V3)** chứ không phải 5 V |
| Thu được nhưng LCD không hiện gì, chương trình báo lỗi nhận dạng | Máy chưa có Internet, hoặc câu nói quá ngắn/nhỏ. Nói rõ và gần micro hơn, nói ít nhất 1–2 giây |
| Bản dịch **sai nghĩa** | Xem [mục 8](#8-giới-hạn-đã-biết) |
| **Loa im** | Kiểm tra: (1) đã nạp bitstream **mới** (bản MAX98357A); (2) LRC→JC1, BCLK→JC2, DIN→JC3, ở hàng lỗ trên; (3) Vin→JC6, GND→JC5; (4) chân `SD` của mô-đun để trống, không nối GND (nối GND là tắt loa); (5) thử `.\run.bat --say "Hello"` để loại trừ lỗi micro/dịch |
| Loa chỉ kêu nhỏ | Gạt **SW0, SW1 lên**. Vẫn nhỏ thì cấp `Vin` bằng +5 V ngoài hoặc nối `GAIN` xuống GND (xem mục 3.3) |
| Loa rè, vỡ tiếng | Hạ SW0/SW1, không dùng `--boost` lớn hơn 1, kiểm tra loa đúng 4–8 Ω |
| `ModuleNotFoundError` (thiếu thư viện) | Chưa chạy `install.bat`, hoặc đang chạy bằng Python khác. Dùng `run.bat` thay vì `python bridge.py` |
| `py` không phải là lệnh | Python chưa cài hoặc chưa mở lại cửa sổ PowerShell sau khi cài |

---

## 8. Giới hạn đã biết

Đây là những chỗ các nhóm có thể cải tiến:

- **Cần Internet.** Âm thanh được gửi lên Google, câu chữ được gửi lên MyMemory. Đừng nói thông tin nhạy cảm.
- **Nhận dạng và dịch chưa chính xác**, nhất là câu ngắn hoặc khi phòng ồn. Dịch vụ miễn phí có giới hạn độ dài và số lượt mỗi ngày.
- Mới dịch một chiều **Việt → Anh**.
- Giọng đọc là giọng có sẵn của Windows.
- Mỗi lần mất điện phải nạp lại bitstream.
- LCD chỉ hiện 32 ký tự mỗi trang.
- Mới thử trên Windows 11, Vivado 2025.2, Python 3.12.
- Mạch loa MAX98357A mới được kiểm tra bằng **mô phỏng**, chưa thử trên phần cứng thật.

---

## 9. Dành cho người muốn sửa code

### Cấu trúc

```
fpga/
  src/            top_full.v  i2s_mic.v  lcd_i2c.v  audio_out.v  uart_rx.v  uart_tx.v
  constraints/    basys3.xdc          (gán chân)
  sim/            tb_top_full.v  run_sim.bat   (mô phỏng toàn hệ thống)
  bitstream/      voicebridge_full.bit         (do build.bat tạo, dùng để nạp)
  build.bat  program.bat  find_vivado.bat  (+ build.tcl, program.tcl)
pc/
  bridge.py       chương trình chính (giao thức, tìm cổng, vòng lặp)
  audio.py        xử lý âm thanh: nhận dạng, giọng đọc
  translate.py    các dịch vụ dịch (thêm dịch vụ mới ở đây)
  test_bridge.py  kiểm tra tự động không cần board
  install.bat  run.bat  check.bat  requirements.txt
docs/             hình minh hoạ, bản PDF của hướng dẫn này
```

### Giao thức USB-UART (1.000.000 baud, 8N1)

| Chiều | Dữ liệu |
|---|---|
| Board → máy tính | `'R'` bắt đầu thu, các cặp byte mẫu âm thanh `{1,s[13:7]}{0,s[6:0]}` (14 bit, 15944 mẫu/giây), `'S'` kết thúc, `'K'` giữ liên lạc |
| Máy tính → board (chữ) | Văn bản ASCII tối đa 32 ký tự, kết thúc bằng `'\n'` (hiện lên LCD) |
| Máy tính → board (tiếng) | `0x02`, 2 byte độ dài, rồi các mẫu 8 bit không dấu 15944 Hz (vào bộ đệm 32 KB của board) |

### Đổi dịch vụ dịch

Mở `pc/translate.py`, thêm một hàm `ten(text, source="vi", target="en") -> str` và đăng ký vào `BACKENDS`, rồi chạy `.\run.bat --backend ten`. Lưu ý các mô hình chạy cục bộ (ví dụ VietAI `envit5-translation`) cần cài thêm PyTorch và vài GB dung lượng.

### Kiểm tra không cần board

```powershell
cd pc
.\.venv\Scripts\python.exe test_bridge.py
```

Kết quả đúng là `ALL CHECKS PASSED`.

### Nguồn gốc

Dự án bắt đầu từ bài lab VoiceBridge W2 và được mở rộng thành bản đầy đủ (mic I2S, LCD I2C, loa I2S qua MAX98357A).
