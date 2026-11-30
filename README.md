# Bài 1: Kết nối Grafana với Prometheus

## 1. Cấu hình Docker Compose

Bài 1 dùng 2 service trong [docker-compose.yml](docker-compose.yml) (Bài 2 thêm `node-exporter`):

| Service | Image | Cổng | Vai trò |
|---|---|---|---|
| `prometheus` | `prom/prometheus:v3.5.0` | `9090:9090` | Thu thập và lưu trữ metrics |
| `grafana` | `grafana/grafana-oss:12.1.1` | `3000:3000` | Truy vấn Prometheus và vẽ dashboard |

Phần cấu hình Grafana được thêm vào:

```yaml
  grafana:
    image: grafana/grafana-oss:12.1.1
    restart: unless-stopped
    ports:
      - "3000:3000"
    environment:
      GF_SECURITY_ADMIN_USER: admin
      GF_SECURITY_ADMIN_PASSWORD: admin
    volumes:
      - grafana-data:/var/lib/grafana
    depends_on:
      - prometheus
```

- Volume `grafana-data` giữ lại data source và dashboard khi container bị xóa và tạo lại.
  Lệnh `docker compose down -v` sẽ xóa luôn volume này.
- `depends_on` chỉ quy định **thứ tự khởi động**. Hai container gọi được nhau là nhờ
  **nằm chung network**, không phải nhờ `depends_on`.
- Tài khoản `admin/admin` chỉ dùng cho bài tập. Khi chạy thật phải đổi mật khẩu.
- Prometheus tự giám sát chính nó (xem [prometheus/prometheus.yml](prometheus/prometheus.yml)),
  nên có sẵn dữ liệu để Grafana truy vấn.

## 2. Chạy hệ thống

```bash
docker compose up -d
docker compose ps
```

- Prometheus: http://localhost:9090
- Grafana: http://localhost:3000

## 3. Các bước thêm Prometheus làm Data Source

1. Mở http://localhost:3000, đăng nhập bằng `admin` / `admin`.
   Nếu Grafana yêu cầu đổi mật khẩu, đặt mật khẩu mới hoặc bấm **Skip**.
2. Ở menu bên trái, chọn **Connections → Data sources**.
3. Bấm **Add data source** (hoặc **Add new data source** nếu đã có data source khác).
4. Chọn **Prometheus**.
5. Ở mục **Connection**, nhập **Prometheus server URL**:

   ```
   http://prometheus:9090
   ```

6. Giữ nguyên các mục khác. Prometheus trong bài không bật xác thực nên để
   **Authentication** là **No Authentication**.
7. Kéo xuống cuối trang, bấm **Save & test**. Kết nối thành công khi hiện thông báo
   **Successfully queried the Prometheus API.**
8. Kiểm tra dữ liệu: vào **Explore**, chọn data source vừa tạo, chuyển sang chế độ **Code**,
   nhập `up` rồi bấm **Run query**. Giá trị `1` nghĩa là Prometheus scrape target thành công.
   Nếu vừa khởi động hệ thống, chờ khoảng 15 giây để có lần scrape đầu tiên.

## 4. Bẫy: `http://localhost:9090` hay `http://prometheus:9090`?

**Đáp án: `http://prometheus:9090`.**

### Ai là người gửi request?

Request truy vấn Prometheus do **server Grafana trong container** gửi đi, không phải trình duyệt.
Trình duyệt chỉ gọi tới Grafana, rồi Grafana gọi tiếp tới Prometheus:

```
┌──────────────────────────── Máy Host ────────────────────────────┐
│  Trình duyệt                                                     │
│      │ http://localhost:3000  (đi qua port mapping 3000:3000)    │
│      ▼                                                           │
│  ┌────────────── Network mặc định của Compose ───────────────┐   │
│  │  ┌─ Container grafana ─┐       ┌─ Container prometheus ─┐ │   │
│  │  │  Grafana :3000      │──✓───►│  Prometheus :9090      │ │   │
│  │  │                     │       └────────────────────────┘ │   │
│  │  │  localhost:9090 ✗   │  http://prometheus:9090          │   │
│  │  │  (trỏ về chính nó)  │                                  │   │
│  │  └─────────────────────┘                                  │   │
│  └───────────────────────────────────────────────────────────┘   │
└──────────────────────────────────────────────────────────────────┘
```

Vì vậy URL phải đúng **từ góc nhìn của container Grafana**.

### Vì sao `localhost` sai?

Mỗi container có **network namespace riêng**, với card mạng, IP và loopback riêng.
`localhost` trong container Grafana là **chính container Grafana**. Trong đó không có
tiến trình nào lắng nghe cổng 9090, nên kết nối bị từ chối (**connection refused**).

**Dễ nhầm:** mở `http://localhost:9090` trên trình duyệt vẫn được. Lý do là trình duyệt chạy
trên **máy Host**, và `ports: "9090:9090"` đưa cổng của container ra **máy Host**.
Port mapping này không đưa cổng 9090 vào `localhost` của container Grafana.

### Vì sao `prometheus` đúng?

1. File Compose không khai báo `networks`, nên Compose tự tạo một **bridge network mặc định**
   tên `<tên project>_default` và đưa cả 2 service vào đó.
2. Trong network này, Docker có **DNS nội bộ** (`127.0.0.11`) để phân giải
   **tên service thành IP của container**.
3. Grafana hỏi DNS tên `prometheus`, nhận IP của container Prometheus rồi kết nối thẳng tới cổng 9090.

Nên dùng tên service thay vì ghi cứng IP, vì IP có thể **thay đổi** khi container được tạo lại,
còn tên service thì không.

### Cổng trong URL là cổng của container

Trong `ports: "HOST:CONTAINER"`, các container gọi nhau bằng **cổng CONTAINER** (số bên phải).
Ví dụ, nếu đổi thành `"9091:9090"`:

| Truy cập từ | URL |
|---|---|
| Trình duyệt trên máy Host | `http://localhost:9091` |
| Grafana trong cùng network | `http://prometheus:9090` (không đổi) |

Nếu chỉ Grafana cần gọi Prometheus thì có thể bỏ hẳn `ports` của Prometheus, Grafana vẫn kết nối được.
Bài này publish cổng 9090 để xem giao diện Prometheus trên trình duyệt.

### Chọn URL theo từng trường hợp

| Grafana | Prometheus | URL data source |
|---|---|---|
| Container | Container, **chung network** (bài này) | `http://prometheus:9090` |
| Container | Cài trực tiếp trên máy Host (Docker Desktop) | `http://host.docker.internal:9090` |
| Cài trực tiếp trên máy Host | Container có publish cổng `9090:9090` | `http://localhost:9090` |

Nếu 2 container nằm ở **2 file Compose khác nhau**, mặc định chúng ở 2 network khác nhau nên không
gọi nhau bằng tên service được. Khi đó cần cho chúng dùng chung một network (khai báo `external: true`).

## 5. Kết quả kiểm chứng

Tạo 2 data source qua API của Grafana, mỗi cái dùng một URL, rồi gọi API kiểm tra kết nối
(`/api/datasources/uid/<uid>/health`):

| URL | HTTP | Kết quả |
|---|---|---|
| `http://localhost:9090` | 400 | `dial tcp [::1]:9090: connect: connection refused` |
| `http://prometheus:9090` | 200 | `Successfully queried the Prometheus API.` |

`[::1]` là địa chỉ loopback IPv6. Điều này cho thấy Grafana đã kết nối về **chính container của nó**.

Truy vấn `up` qua data source `http://prometheus:9090` trả về giá trị `1`:

```json
{"metric":{"__name__":"up","instance":"localhost:9090","job":"prometheus"},"value":[1796028699.874,"1"]}
```

`instance="localhost:9090"` ở đây **không sai**. Đây là target trong `prometheus.yml`, do **Prometheus**
tự scrape chính nó, nên `localhost` trỏ đúng về container Prometheus.

### Kiểm tra trên giao diện Grafana

Data source `prometheus` dùng URL `http://prometheus:9090`:

![Data source prometheus dùng URL http://prometheus:9090](docs/images/bai1-data-source-url.png)

Vào **Explore**, chọn data source `prometheus` và chạy truy vấn `up`:

![Truy vấn up trong Grafana Explore](docs/images/bai1-explore-query-up.png)

Kết quả `up = 1`, nghĩa là Grafana đã đọc được dữ liệu từ Prometheus:

![Kết quả truy vấn up bằng 1](docs/images/bai1-explore-ket-qua-up.png)

### Kiểm tra DNS nội bộ

Chạy lệnh sau để phân giải tên `prometheus` từ container Grafana:

```bash
docker compose exec grafana getent hosts prometheus
# 172.23.0.2        prometheus  prometheus   (IP có thể khác trên mỗi máy)
```

## 6. Kết luận

- `localhost` luôn là **nơi gửi request**. Ở đây nơi gửi là container Grafana, nên `localhost:9090` sai.
- Các container chung network gọi nhau bằng **tên service + cổng của container**: `http://prometheus:9090`.

---

# Bài 2: Vẽ biểu đồ sức khỏe VPS

## 1. Chuẩn bị dữ liệu

Các metric `node_*` do **Node Exporter** cung cấp, nên cần thêm:

- Service `node-exporter` trong [docker-compose.yml](docker-compose.yml). Cổng 9100 chỉ dùng trong
  mạng nội bộ, không publish ra ngoài.
- Job `node` trong [prometheus/prometheus.yml](prometheus/prometheus.yml), target là `node-exporter:9100`.

```bash
docker compose up -d
docker compose restart prometheus   # để Prometheus đọc lại prometheus.yml
```

Mở http://localhost:9090/targets, job `node` phải ở trạng thái **UP**. Chờ khoảng 1 phút để có đủ
dữ liệu tính CPU.

> Khi chạy bằng Docker Desktop trên Windows, Node Exporter đo **máy ảo Linux (WSL2)** của Docker,
> không đo trực tiếp Windows. Số liệu có thể khác Task Manager. Trên VPS Linux, nó đo chính VPS đó.

## 2. Tạo Dashboard mới

1. Vào **Dashboards → New → New dashboard**.
2. Bấm **Add visualization**, chọn data source `prometheus`.
3. Tạo 2 panel theo mục 3 và 4. Ở ô truy vấn, chọn chế độ **Code** để dán PromQL.
4. Bấm **Save dashboard**, đặt tên `Bài 2 - Sức khỏe VPS`.

**Cách nhanh:** vào **Dashboards → New → Import**, tải lên file
[dashboards/bai2-vps-health.json](dashboards/bai2-vps-health.json), chọn data source `prometheus`
rồi bấm **Import**.

## 3. Panel 1: CPU đang sử dụng (Time series)

```promql
100 * (1 -
  sum by (instance) (rate(node_cpu_seconds_total{job="node", mode="idle"}[$__rate_interval]))
  /
  sum by (instance) (rate(node_cpu_seconds_total{job="node"}[$__rate_interval]))
)
```

| Thành phần | Ý nghĩa |
|---|---|
| `node_cpu_seconds_total` | **Counter**: tổng số giây CPU ở từng `mode` (`idle`, `user`, `system`...), tính riêng từng core |
| `rate(...)` | Tốc độ tăng mỗi giây. Counter chỉ tăng dần nên phải dùng `rate()` mới biết mức sử dụng gần đây |
| `sum by (instance)` | Cộng tất cả các core của từng máy chủ |
| `idle / tổng mọi mode` | Tỷ lệ thời gian CPU rảnh |
| `100 * (1 - ...)` | Phần trăm thời gian CPU không rảnh. Cách tính này gồm cả `iowait` và `steal` |
| `$__rate_interval` | Biến của **Grafana**, tự chọn khoảng thời gian phù hợp. Khi chạy trên giao diện Prometheus, thay bằng `1m` |

Chỉnh ở thanh bên phải:

1. Chọn loại biểu đồ **Time series**.
2. **Panel options → Title**: `CPU đang sử dụng (%)`.
3. **Standard options → Unit → Misc → Percent (0-100)**.
4. **Standard options**: **Min** = `0`, **Max** = `100`.

Truy vấn đã nhân 100 nên phải chọn **Percent (0-100)**. Nếu chọn **Percent (0.0-1.0)**,
Grafana sẽ nhân thêm 100 lần nữa, ví dụ 1,3% thành 130%.

### Vì sao không dùng công thức phổ biến hơn?

```promql
100 - (avg by (instance) (rate(node_cpu_seconds_total{job="node", mode="idle"}[$__rate_interval])) * 100)
```

Công thức này thường cho kết quả đúng, nhưng giả định mỗi core luôn có **đúng 1 giây CPU cho mỗi
giây đồng hồ**. Khi test trên Docker Desktop (WSL2), giả định này bị sai. Có lần hai lần scrape chỉ
cách nhau **14,16 giây** theo timestamp, nhưng `idle` của một core lại tăng **14,84 giây**.
Kết quả trên cùng dữ liệu (dùng `[1m]`, các giá trị cách nhau 15 giây):

| Công thức | Kết quả (%) |
|---|---|
| Chỉ dùng `idle` | 58.17, 31.61, **-0.27, -2.93, -0.74, -2.55** |
| `idle / tổng mọi mode` | 2.14, 1.42, 1.34, 0.85, 1.11, 1.21 |

- Với công thức chỉ dùng `idle`, hai giá trị đầu cao bất thường vì hệ thống vừa khởi động, chưa có
  đủ dữ liệu cho cả khoảng `[1m]`. Các giá trị sau **bị âm** do sai lệch thời gian nói trên.
- Khi chia `idle` cho tổng, cả tử và mẫu đều bị ảnh hưởng gần như nhau nên sai số triệt tiêu.
- Chỉ đặt **Min = 0** không sửa được dữ liệu sai, mà chỉ khiến phần âm không hiện trên biểu đồ.

## 4. Panel 2: RAM còn trống (Stat)

```promql
node_memory_MemFree_bytes{job="node"}
```

`node_memory_MemFree_bytes` là **Gauge** (giá trị có thể tăng hoặc giảm), nên đọc trực tiếp,
**không dùng `rate()`**.

Chỉnh truy vấn và thanh bên phải:

1. Dưới ô truy vấn, mở **Options → Type → Instant** để chỉ lấy giá trị mới nhất.
2. Chọn loại biểu đồ **Stat**.
3. **Panel options → Title**: `RAM còn trống`.
4. **Value options → Calculation → Last \***: hiển thị giá trị cuối cùng khác null.
5. **Stat styles → Graph mode → None**: chỉ hiện một con số lớn.
6. **Standard options → Unit → Data → bytes(SI)**, **Decimals** = `2`.

## 5. Bẫy: hiển thị Bytes thành MB/GB mà không nhân chia trong truy vấn

**Đáp án:** giữ nguyên truy vấn và chọn **Standard options → Unit → Data → bytes(SI)**.

Unit cho Grafana biết **dữ liệu gốc đang là bytes**. Grafana tự đổi sang đơn vị dễ đọc
(kB, MB, GB...) khi hiển thị, còn dữ liệu gốc không thay đổi.

Ví dụ với giá trị `6042361856` bytes đo được khi test:

| Unit trong Grafana | Cách quy đổi | Hiển thị |
|---|---|---|
| **bytes(SI)** (dùng trong bài) | 1 GB = 1000³ bytes | **6.04 GB** |
| **bytes(IEC)** | 1 GiB = 1024³ bytes | 5.63 GiB |
| **megabytes(SI)** (**sai**) | Hiểu nhầm giá trị gốc là MB | 6.04 PB |

- **Không chọn megabytes** vì dữ liệu gốc là **bytes**. Unit phải khớp với đơn vị của
  **dữ liệu gốc**, không phải đơn vị muốn hiển thị.
- **bytes(SI)** tự chọn MB hay GB theo độ lớn: 850000000 bytes hiện là `850 MB`, còn 6042361856 bytes
  hiện là `6.04 GB` (khoảng 6042 MB). Số chữ số thập phân tùy vào **Decimals**.
- Không chia thủ công trong truy vấn rồi vẫn để Unit là bytes. Khi đó giá trị bị quy đổi hai lần nên sai.

## 6. Lưu ý: `MemFree` và `MemAvailable`

| Metric | Ý nghĩa | Đo cùng lúc khi test |
|---|---|---|
| `node_memory_MemFree_bytes` | RAM hoàn toàn chưa dùng | 6054301696 bytes (6.05 GB) |
| `node_memory_MemAvailable_bytes` | Ước tính RAM có thể cấp cho ứng dụng mới mà không cần swap, gồm cả phần cache thu hồi được | 6943227904 bytes (6.94 GB) |

Linux dùng RAM trống làm cache, nên `MemFree` có thể rất thấp dù máy chưa thiếu RAM.
Bài này dùng `MemFree` theo yêu cầu đề. Nhưng để **quyết định nâng cấp server**, nên theo dõi
`node_memory_MemAvailable_bytes{job="node"}` theo thời gian để tránh tốn tiền nâng cấp khi chưa cần.

## 7. Chọn loại biểu đồ

**Biểu đồ Gauge** của Grafana khác với **kiểu metric Gauge** của Prometheus.

| Biểu đồ | Phù hợp khi | Ví dụ |
|---|---|---|
| **Time series** | Xem xu hướng theo thời gian | CPU (panel 1) |
| **Stat** | Xem nhanh một con số quan trọng | RAM còn trống (panel 2) |
| **Gauge** | Xem giá trị so với mức tối thiểu, tối đa | % ổ đĩa đã dùng, từ 0 đến 100 |

## 8. Kết quả kiểm chứng

Dashboard đã được import vào Grafana 12.1.1 qua API. Truy vấn của cả 2 panel được chạy qua API của Grafana:

| Kiểm tra | Kết quả |
|---|---|
| Target `node-exporter:9100` | `up = 1` |
| Import file dashboard JSON | Thành công |
| Panel CPU, Unit `percent` (**Percent (0-100)**) | Không lỗi, giá trị từ 0.85% đến 2.13%, không có số âm |
| Panel RAM, Unit `decbytes` (**bytes(SI)**) | Không lỗi, trả về `6042361856` bytes |

API trả về số bytes gốc. Các giá trị hiển thị ở mục 5 được tính theo quy tắc đổi đơn vị của Grafana.

## 9. Triển khai và kết quả trên VPS thật

### Triển khai an toàn

Grafana và Prometheus **không được mở trực tiếp ra Internet**. Trên VPS, hai cổng chỉ được mở tại
`127.0.0.1`:

```bash
sed -i 's/"9090:9090"/"127.0.0.1:9090:9090"/; s/"3000:3000"/"127.0.0.1:3000:3000"/' docker-compose.yml
docker compose up -d
```

Từ máy cá nhân, truy cập qua SSH tunnel (thay `user` và `IP_VPS`):

```bash
ssh -N -L 13000:127.0.0.1:3000 -L 19090:127.0.0.1:9090 user@IP_VPS
```

- Grafana của VPS: http://localhost:13000
- Prometheus của VPS: http://localhost:19090
- Data source trong Grafana vẫn là `http://prometheus:9090`. Cổng `19090` chỉ dành cho máy cá nhân.

Khi thử truy cập thẳng cổng 3000 và 9090 qua IP của VPS từ máy cá nhân, cả hai đều timeout.

### Dashboard

![Dashboard sức khỏe VPS với biểu đồ CPU và RAM còn trống](docs/images/bai2-dashboard-vps.png)

Số liệu lấy từ Prometheus của VPS tại một thời điểm trước khi chụp ảnh:

| Chỉ số | Giá trị |
|---|---|
| Số core CPU | 1 |
| CPU đang sử dụng | 4.25% |
| Tổng RAM | 996679680 bytes (996.68 MB) |
| `MemFree` | 72421376 bytes (72.42 MB) |
| `MemAvailable` | 390242304 bytes (390.24 MB, khoảng 39% tổng RAM) |

- **Unit:** vẫn dùng `bytes(SI)` và giữ nguyên truy vấn, panel RAM trên VPS hiện **72.47 MB**, còn giá trị
  đo trên máy cá nhân được đổi thành GB (6.04 GB). Grafana tự chọn MB hoặc GB theo độ lớn.
- **RAM:** `MemFree` chỉ còn khoảng 72 MB nhưng `MemAvailable` vẫn còn khoảng 390 MB. Nếu chỉ nhìn
  `MemFree` thì dễ kết luận nhầm là VPS sắp hết RAM. Cần theo dõi thêm theo thời gian trước khi nâng cấp.

### Vì sao CPU gần 100% lúc đầu?

Prometheus khởi động lúc 16:16:32. Khoảng 30 giây sau, tỷ lệ thời gian CPU theo từng `mode` là:

| Thời điểm | `idle` | `iowait` | `user` | `system` | `steal` |
|---|---|---|---|---|---|
| 16:17:02 | 0.0% | **60.1%** | 26.2% | 9.1% | 3.6% |
| 16:18:02 | 92.7% | 2.8% | 2.9% | 1.3% | 0.2% |

Phần lớn mức tăng là **`iowait`** (CPU rảnh trong lúc chờ đọc/ghi đĩa), trùng với lúc stack khởi động.
Công thức trong bài tính mọi thời gian không phải `idle`, nên gồm cả `iowait`. Vì vậy,
CPU gần 100% ở đây **không có nghĩa là ứng dụng dùng hết CPU để tính toán**. Khoảng một phút sau,
mức sử dụng giảm còn khoảng 7%, rồi chủ yếu dao động quanh 4-10%.

Để xem CPU đang dùng vào việc gì, tách theo `mode`:

```promql
100 * sum by (mode) (rate(node_cpu_seconds_total{job="node"}[$__rate_interval]))
  / ignoring(mode) group_left
sum(rate(node_cpu_seconds_total{job="node"}[$__rate_interval]))
```

Truy vấn này dành cho **một máy chủ**, như trong bài.

## 10. Kết luận

- CPU là **Counter** nên dùng `rate()`, rồi chia `idle` cho tổng mọi mode. RAM là **Gauge** nên đọc trực tiếp.
- Chọn **Unit** theo đơn vị của dữ liệu gốc (bytes), Grafana sẽ tự đổi sang MB hoặc GB.
