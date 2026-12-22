# VoiceBridge – máy phiên dịch Việt → Anh trên Basys 3

Giữ nút **BTNU** trên board Basys 3, nói một câu tiếng Việt, rồi nhả nút. Máy tính nhận dạng giọng nói, dịch sang tiếng Anh, **hiện chữ lên màn hình LCD** và **đọc to ra loa**.

![Tổng quan](docs/overview.svg)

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
| 6. Nói | **Máy tính → FPGA → loa** | Máy đọc câu tiếng Anh bằng giọng Windows, gửi từng mẫu âm thanh xuống board; FPGA lưu vào bộ đệm 32 KB và phát ra loa bằng tín hiệu PWM |

Máy tính đảm nhận các khâu nặng về tính toán và cần dữ liệu ngôn ngữ (nhận dạng, dịch, đọc). FPGA đảm nhận các khâu cần đúng thời gian (thu mẫu, chạy LCD, phát mẫu ra loa). Hai bên nói chuyện với nhau bằng một giao thức nhỏ trên cổng USB (mô tả ở [mục 9](#9-dành-cho-người-muốn-sửa-code)).

**Chất lượng dịch hiện nay ở mức nào.** Thiết bị chạy đúng từ đầu đến cuối, nhưng chất lượng bản dịch phụ thuộc hoàn toàn vào dịch vụ MyMemory và còn hạn chế:

- Câu thông dụng thường ra đúng; một số câu ngắn hoặc mơ hồ bị dịch sai. Ví dụ đã gặp: "Hôm nay là thứ mấy" ra `- Four.`, "Thời tiết hôm nay thế nào" ra `Have you woken up long`. MyMemory là kho câu do cộng đồng đóng góp nên có cặp câu bị lưu sai, và lọc theo điểm chất lượng của nó **không** khắc phục được.
- Nhận dạng giọng nói của Google đôi khi nghe sai từ, nhất là khi phòng ồn hoặc nói quá ngắn.
- Cần Internet, và âm thanh được gửi lên Google.

Phần dịch được tách riêng thành một file (`pc/translate.py`) có cơ chế "backend", nên có thể thay bằng dịch vụ hoặc mô hình tốt hơn mà không đụng tới phần cứng hay mạch FPGA. Các hướng có thể thử: mô hình dịch Việt–Anh chạy cục bộ (ví dụ VietAI `envit5-translation`, cần cài PyTorch và vài GB dung lượng), hoặc một API dịch thương mại. **Hai hướng này chưa được cài và chưa được thử trong repo này.**

| Thư mục | Nội dung |
|---|---|
| [`fpga/`](fpga) | Mã nguồn Verilog **và file bitstream đã biên dịch sẵn** (`fpga/bitstream/voicebridge_full.bit`) để nạp vào Basys 3 |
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

### Phần cứng

| # | Thiết bị | Số lượng | Ghi chú |
|---|---|---|---|
| 1 | Board **Digilent Basys 3** (FPGA Artix-7 `xc7a35t`) | 1 | Kèm cáp micro-USB |
| 2 | Micro **INMP441** (I2S, 6 chân) | 1 | Loại mô-đun đã hàn sẵn chân |
| 3 | Màn hình **LCD1602 có mạch I2C** (4 chân: GND, VCC, SDA, SCL) | 1 | Địa chỉ I2C `0x27` hoặc `0x3F` đều được |
| 4 | Loa **8 Ω** | 1 | Loa nhỏ (ví dụ PB-503A trên bộ trainer) |
| 5 | Transistor **NPN 2N2222** (còn có tên P2N2222A, PN2222) | 1 | Không dùng L7805 (đó là IC ổn áp, không phải transistor) |
| 6 | Điện trở **1.2 kΩ** (1k đến 1.5k đều được) | 1 | Nếu không chắc giá trị, đo bằng đồng hồ vạn năng |
| 7 | Điện trở **100 Ω** | 1 | Có thể mắc thêm một con 100 Ω song song để loa to hơn |
| 8 | Breadboard có nguồn **+5V và GND** | 1 | Tác giả dùng bộ trainer **PB-503A** |
| 9 | Dây cắm **cái–cái** (female–female) | 10 | 6 dây cho mic, 4 dây cho LCD |
| 10 | Dây cắm **đực–đực** (male–male) | 6 trở lên | Nối Basys 3 với breadboard, và đấu mạch loa |

### Máy tính

- Windows 10 hoặc 11, có Internet (cần cho nhận dạng giọng nói và dịch).
- Một cổng USB trống.

> **Không cần** mua thêm bộ khuếch đại âm thanh. Mạch loa dùng transistor ở trên là đủ, tuy tiếng sẽ khá nhỏ (xem mục [loa nhỏ](#7-xử-lý-lỗi-thường-gặp)).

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

> ⚠️ **Rút cáp USB khỏi Basys 3 và tắt nguồn breadboard trước khi đấu dây.** Chỉ cấp điện khi đã kiểm tra xong.

### 3.1. Cách đọc cổng Pmod của Basys 3

Basys 3 có 4 cổng Pmod; dự án dùng **JA, JB, JC**. Mỗi cổng có **hai dãy 6 chân**.

- **Chỉ dùng dãy xa mép board nhất (dãy trên)**, các chân đánh số 1–6. Dãy dưới là chân khác, không dùng.
- Cạnh mỗi cổng có in sẵn **số 1, GND và 3V3** để đối chiếu. Chân 5 là **GND**, chân 6 là **3V3** (3,3 V).
- Đặt board sao cho **công tắc gạt quay về phía bạn, cổng USB ở phía xa**. Khi đó **JA nằm ở cạnh trái**, **JB và JC nằm ở cạnh phải**.
- ⚠️ Chân Pmod chỉ chịu **3,3 V**. **Không bao giờ** đưa +5 V vào bất kỳ chân nào của Basys 3.

![Sơ đồ đi dây](docs/wiring.svg)

### 3.2. Bảng nối dây

**Micro INMP441 → cổng JA**

| Chân trên mic | Nối vào | Chân trên board |
|---|---|---|
| SCK | JA1 | J1 |
| WS | JA2 | L2 |
| SD | JA3 | J2 |
| L/R | JA4 | G2 |
| GND | JA5 | GND |
| VDD | JA6 | 3V3 |

**LCD1602 + I2C → cổng JB** (LCD chạy 3,3 V; đã thử, hoạt động tốt)

| Chân trên LCD | Nối vào | Chân trên board |
|---|---|---|
| SCL | JB1 | A14 |
| SDA | JB2 | A16 |
| GND | JB5 | GND |
| VCC | JB6 | 3V3 |

Chân trên mô-đun LCD của bạn có thể nằm theo thứ tự khác với bảng. Hãy nối theo **tên chân in trên mô-đun**, không theo thứ tự.

**Loa → cổng JC, qua mạch transistor** (chi tiết ở mục 3.3)

| Từ | Đến |
|---|---|
| JC1 | điện trở 1.2 kΩ, đầu kia vào chân **B** của 2N2222 |
| JC5 (GND) | ray **GND** của breadboard |
| JC6 (3V3) | **để trống** |

### 3.3. Mạch loa trên breadboard

Basys 3 chỉ cấp được dòng rất nhỏ, không đủ kéo loa. Vì vậy chân **JC1** chỉ điều khiển một transistor, còn loa lấy điện từ nguồn **+5 V của breadboard**.

![Mạch loa](docs/speaker-circuit.svg)

Các bước, làm theo hình B:

1. Trên breadboard, **các lỗ trong cùng một cột dọc (5 lỗ) được nối với nhau**. Chân nào cùng cột thì thông nhau. Với bộ PB-503A, hãy kiểm tra hướng này trên board của bạn bằng đồng hồ vạn năng chế độ thông mạch nếu chưa chắc.
2. Cắm transistor 2N2222 sao cho **ba chân nằm ở ba cột khác nhau** (hình vẽ: cột 1, 2, 3).
3. Xác định chân của 2N2222. **Thứ tự chân tuỳ hãng sản xuất**: nhiều loại, nhìn mặt phẳng hướng về phía bạn, là **E – B – C** từ trái sang phải; loại P2N2222A thì ngược lại là C – B – E. Nếu loa không kêu, tắt nguồn rồi **đổi chỗ chân E và C** (đổi hai chân này không làm hỏng mạch).
4. Nối **E (emitter)** vào ray **GND** của breadboard.
5. Nối điện trở **1.2 kΩ** từ cột của chân **B** sang một cột trống, rồi nối cột trống đó với **JC1** của Basys 3 bằng một dây.
6. Nối chân **C (collector)** vào **một cực của loa** (cực 1).
7. Nối **cực còn lại của loa** (cực 2) qua điện trở **100 Ω** vào ray **+5 V** của breadboard.
8. Nối ray **GND** của breadboard với chân **JC5** của Basys 3 (để hai bên cùng mức 0 V). **Bước này bắt buộc.**
9. **Không cần diode.** Nếu bạn đã lỡ cắm một sợi dây hoặc diode nối +5 V với chân C, hãy **gỡ ra ngay**: dây đó làm chập +5 V xuống transistor.

> Bộ trainer PB-503A có nhiều ray ở phía trên: **+5V**, **+V**, **−V** (điều chỉnh tới 15 V) và **GND**. Hãy chắc chắn dây GND cắm vào ray **GND**, dây 100 Ω đi vào ray **+5V**, và **không cắm vào +V / −V**.

### 3.4. Kiểm tra trước khi cấp điện

Đánh dấu từng mục:

- [ ] Dây mic: 6 dây vào đúng JA1–JA6, dây đỏ VDD vào **JA6 (3V3)**, dây đen GND vào **JA5 (GND)**.
- [ ] Dây LCD: SCL→JB1, SDA→JB2, GND→JB5, VCC→JB6.
- [ ] Chỉ dùng **dãy chân trên** của mỗi cổng Pmod.
- [ ] **JC6 để trống**. Không có dây +5 V nào chạm vào chân của Basys 3.
- [ ] Ray GND của breadboard đã nối với JC5.
- [ ] Điện trở loa 100 Ω nối vào +5 V, **không phải** vào +V hay −V.

Khi xong, cắm cáp USB vào Basys 3 và bật nguồn breadboard. Nếu thấy chip nóng, có mùi khét hoặc đèn nguồn tắt, **rút điện ngay** và kiểm tra lại dây.

---

## 4. Nạp chương trình vào Basys 3

File bitstream đã biên dịch sẵn nằm ở **`fpga/bitstream/voicebridge_full.bit`**, nên bạn **không cần** tự biên dịch. Bitstream **mất khi tắt điện board**, vì vậy mỗi lần cắm lại USB bạn cần nạp lại.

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

### (Tuỳ chọn) Tự biên dịch lại từ mã nguồn

Chỉ cần khi bạn sửa file trong `fpga/src/`. Mất khoảng vài phút:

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
| `.\run.bat --boost 4` | Tăng độ lớn tiếng (từ 1 đến 5, mặc định 2.5). Số quá cao có thể bị rè |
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
| **SW0, SW1** | Âm lượng loa. Cả hai gạt xuống: nhỏ nhất. Cả hai gạt lên: to nhất |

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
| LD2 không sáng | Chưa nối được với LCD. Kiểm tra dây SCL (JB1), SDA (JB2), GND (JB5), VCC (JB6) |
| Mức đèn LD8–15 không đổi khi nói | Kiểm tra 6 dây micro. Dây **L/R phải nối JA4**, VDD vào **JA6 (3V3)** chứ không phải 5 V |
| Thu được nhưng LCD không hiện gì, chương trình báo lỗi nhận dạng | Máy chưa có Internet, hoặc câu nói quá ngắn/nhỏ. Nói rõ và gần micro hơn, nói ít nhất 1–2 giây |
| Bản dịch **sai nghĩa** | Xem [mục 8](#8-giới-hạn-đã-biết) |
| **Loa im** | Kiểm tra: (1) ray GND của breadboard đã nối JC5; (2) đổi chỗ chân E và C của transistor; (3) điện trở loa 100 Ω nối đúng ray **+5V**; (4) thử `.\run.bat --say "Hello"` để loại trừ lỗi micro/dịch |
| Loa chỉ kêu nhỏ | Gạt **SW0, SW1 lên**, chạy `.\run.bat --boost 4`, mắc thêm một điện trở 100 Ω **song song** với con 100 Ω hiện có (còn 50 Ω, dòng lớn hơn). Muốn to rõ hẳn thì dùng mô-đun khuếch đại như PAM8403 |
| `ModuleNotFoundError` (thiếu thư viện) | Chưa chạy `install.bat`, hoặc đang chạy bằng Python khác. Dùng `run.bat` thay vì `python bridge.py` |
| `py` không phải là lệnh | Python chưa cài hoặc chưa mở lại cửa sổ PowerShell sau khi cài |

---

## 8. Giới hạn đã biết

- **Cần Internet.** Âm thanh bạn nói được gửi lên **Google (Web Speech)** để chuyển thành chữ. Câu chữ được gửi lên **MyMemory** để dịch. Đừng dùng khi nói thông tin nhạy cảm.
- **Bản dịch đôi khi sai.** MyMemory là kho "bộ nhớ dịch" do cộng đồng đóng góp, một số cặp câu bị lưu sai (ví dụ "Hôm nay là thứ mấy" có thể ra `- Four.`). Đây là lỗi của dịch vụ, không phải của board. Muốn chính xác hơn cần thay bằng một mô hình dịch tốt hơn (xem mục 9).
- MyMemory chỉ nhận câu tối đa **500 byte** và có hạn mức dùng miễn phí mỗi ngày. Đặt biến môi trường `MYMEMORY_EMAIL` bằng email của bạn sẽ tăng hạn mức.
- Giọng đọc tiếng Anh dùng **giọng của Windows** (offline), âm thanh qua loa nhỏ sẽ không hay như giọng thật.
- Mỗi lần mất điện board phải **nạp lại** bitstream.
- LCD hiển thị tối đa 32 ký tự mỗi trang; câu dài được chia thành nhiều trang.
- Dự án chỉ được thử trên Windows 11 với Vivado 2025.2 và Python 3.12.

---

## 9. Dành cho người muốn sửa code

### Cấu trúc

```
fpga/
  src/            top_full.v  i2s_mic.v  lcd_i2c.v  audio_out.v  uart_rx.v  uart_tx.v
  constraints/    basys3.xdc          (gán chân)
  sim/            tb_top_full.v  run_sim.bat   (mô phỏng toàn hệ thống)
  bitstream/      voicebridge_full.bit         (đã biên dịch, dùng để nạp)
  build.bat  program.bat  find_vivado.bat  (+ build.tcl, program.tcl)
pc/
  bridge.py       chương trình chính (giao thức, tìm cổng, vòng lặp)
  audio.py        xử lý âm thanh: nhận dạng, giọng đọc
  translate.py    các dịch vụ dịch (thêm dịch vụ mới ở đây)
  test_bridge.py  kiểm tra tự động không cần board
  install.bat  run.bat  check.bat  requirements.txt
docs/             hình minh hoạ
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

Dự án bắt đầu từ bài lab VoiceBridge W2 và được mở rộng thành bản đầy đủ (mic I2S, LCD I2C, loa).
