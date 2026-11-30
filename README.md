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

---

# Bài 3: Import Template JVM (Micrometer) - ID 4701

## 1. Số liệu JVM lấy từ đâu?

Không cần service riêng để đo JVM. **App Spring Boot tự cung cấp số liệu**:

```
JVM → Micrometer → /actuator/prometheus → Prometheus → Grafana (dashboard 4701)
```

| File | Thay đổi |
|---|---|
| [build.gradle](build.gradle) | Thêm `webmvc`, `actuator` và `micrometer-registry-prometheus` |
| [application.yaml](src/main/resources/application.yaml) | Mở endpoint `health`, `prometheus` và thêm tag `application` |
| [HelloController.java](src/main/java/org/example/md05_session14_homework/HelloController.java) | API `/api/hello` để tạo số liệu HTTP |
| [Dockerfile](Dockerfile), [.dockerignore](.dockerignore) | Đóng gói app thành image |
| [docker-compose.yml](docker-compose.yml) | Thêm service `spring-app`, chỉ mở cổng 8080 tại `127.0.0.1` |
| [prometheus/prometheus.yml](prometheus/prometheus.yml) | Thêm job `spring-app`, `metrics_path: '/actuator/prometheus'` |

## 2. Chạy và kiểm tra

```bash
docker compose up -d --build
docker compose restart prometheus   # để Prometheus đọc lại prometheus.yml
```

1. http://localhost:8080/actuator/prometheus phải có các dòng `jvm_...`.
2. http://localhost:9090/targets: job `spring-app` phải **UP**.
3. Gọi http://localhost:8080/api/hello nhiều lần để có số liệu HTTP.

## 3. Import dashboard bằng ID 4701

1. Tìm template trên trang Grafana Dashboards:
   [JVM (Micrometer)](https://grafana.com/grafana/dashboards/4701), ID là **4701**.
2. Trong Grafana, vào **Dashboards → New → Import** (hoặc mở http://localhost:3000/dashboard/import).
3. Nhập **`4701`** vào ô ID hoặc URL rồi bấm **Load**. Grafana cần kết nối được Internet.
4. Chọn data source **prometheus** rồi bấm **Import**.
5. Trên dashboard, chọn **Application** = `MD05_Session14_Homework` và **Instance** = `spring-app:8080`.

Nếu Grafana không có Internet, tải file JSON từ trang của template rồi dùng **Upload dashboard JSON file**.

Template có sẵn cả 5 thông số đề yêu cầu (số liệu đo khi test tải ở mục 6):

| Thông số | Panel | Giá trị đo được |
|---|---|---|
| Heap Memory | JVM Heap | 56.1 MiB |
| Non-Heap | JVM Non-Heap | 60.7 MiB |
| Garbage Collection time | GC Pressure, Pause Durations | Trung bình 2.76 ms mỗi lần dừng |
| Thread count | Threads | 22 thread |
| HTTP request latency | Duration | Trung bình 0.136 ms |

## 4. Bẫy: biến `application` trống

**Đáp án:** thiếu dòng `application: ${spring.application.name}` trong `management.metrics.tags`:

```yaml
spring:
  application:
    name: MD05_Session14_Homework

management:
  metrics:
    tags:
      application: ${spring.application.name}
```

(Project dùng `application.yaml`, tương đương `application.yml`.)

### Nguyên nhân

- Biến **Application** lấy giá trị bằng `label_values(application)`, tức là các giá trị của **nhãn**
  `application` trong Prometheus. Metric không có nhãn này thì danh sách trống.
- Các truy vấn của dashboard đều lọc theo `application="$application"`.
- Chỉ khai báo `spring.application.name` là **chưa đủ**: khi test, metric vẫn không có nhãn.
  `management.metrics.tags` mới gắn nhãn vào các metric của Micrometer.

| | Thiếu tag | Đã có tag |
|---|---|---|
| Metric | `jvm_memory_used_bytes{area="heap",...}` | `jvm_memory_used_bytes{application="MD05_Session14_Homework",area="heap",...}` |
| `/api/v1/label/application/values` | `"data":[]` | `"data":["MD05_Session14_Homework"]` |
| Ô Application | Trống | `MD05_Session14_Homework` |

### Cách sửa

Thêm tag, sau đó **build lại image** vì file YAML nằm trong file `.jar`.
Lệnh `docker compose restart` không áp dụng thay đổi này:

```bash
docker compose up -d --build spring-app
```

Chờ khoảng 1 phút rồi tải lại trang dashboard để Grafana cập nhật danh sách Application.

**Thiếu tag: ô Application trống**

![Dashboard 4701 khi thiếu tag, ô Application trống](docs/images/bai3-thieu-tag-application.png)

**Đã có tag: ô Application hiện tên app**

![Dashboard 4701 khi đã có tag, ô Application hiện tên app](docs/images/bai3-da-co-tag-application.png)

### Vì sao ô Application trống mà nhiều biểu đồ vẫn có số liệu?

Khi test trên **Grafana 12.1.1**, ô Application trống nhưng phần lớn panel **không báo "No data"** như đề mô tả:

- Biến trống nên điều kiện lọc là `application=""`.
- Trong PromQL, `application=""` **khớp cả metric không có nhãn `application`**, nên truy vấn vẫn có kết quả.

Nếu biến mang một giá trị không khớp với metric nào, panel sẽ báo **No data**. Dù panel có hiện số liệu hay không,
vẫn phải thêm tag: thiếu nó thì **không thể chọn app theo tên**, và các app chưa có tag đều bị gom vào
cùng một nhóm không tên.

### Panel "No data" không phải do thiếu tag

Sau khi thêm tag, 3 panel sau vẫn trống khi test:

| Panel | Nguyên nhân |
|---|---|
| **Errors** | Chưa có request nào trả về lỗi 5xx |
| **Utilisation** | App chưa có metric `tomcat_threads_*`. Có thể bật bằng `server.tomcat.mbeanregistry.enabled: true` (chưa thử trong bài) |
| **JVM Process Memory** | App chưa có metric `process_memory_*`, cần thêm thư viện ngoài |

## 5. Ba biểu đồ quan trọng nhất

### 5.1. JVM Heap

Heap là vùng nhớ chứa **các object** do ứng dụng tạo ra và được GC dọn dẹp.

| Đường | Ý nghĩa |
|---|---|
| `used` | Bộ nhớ đang dùng, gồm cả object không còn cần nhưng **chưa được GC dọn** |
| `committed` | Bộ nhớ JVM được đảm bảo có để dùng |
| `max` | Giới hạn tối đa của Heap |

- **Bình thường:** `used` tăng dần rồi giảm sau GC, tạo thành hình **răng cưa**.
- **Đáng lo:** **mức thấp nhất sau GC cứ tăng dần** trong thời gian dài. Đây là dấu hiệu có thể bị
  **rò rỉ bộ nhớ (memory leak)**. Nếu không còn đủ Heap, app có thể gặp `OutOfMemoryError: Java heap space`.
- Không nên kết luận chỉ từ một thời điểm `used` cao, vì có thể GC chưa chạy.
- Trên biểu đồ của bài, `used` (56.1 MiB) nhỏ hơn nhiều so với `max` (5.82 GiB) nên gần như nằm sát trục.
  Hình răng cưa dễ thấy hơn ở panel **G1 Eden Space**.

**Non-Heap** (Metaspace, code cache...) chủ yếu chứa thông tin về class và mã máy do JIT biên dịch.
Nếu Metaspace tăng liên tục, có thể class được nạp nhưng không được giải phóng.

### 5.2. Garbage Collection: GC Pressure và Pause Durations

GC dọn object không còn được dùng. Trong khoảng dừng **Stop-The-World**, **các thread của ứng dụng phải tạm dừng**,
nên request đang xử lý cũng bị chậm.

| Panel | Cho biết |
|---|---|
| **GC Pressure** | Ước tính phần năng lực CPU liên quan đến thời gian dừng GC (thời gian dừng chia cho số core). Đây không phải toàn bộ CPU mà GC sử dụng |
| **Pause Durations** | Thời gian dừng trung bình (`avg`) và dài nhất gần đây (`max`) |
| **Collections** | Số lần GC mỗi giây |

- **Bình thường:** các lần dừng ngắn và thời gian dừng ổn định.
- **Đáng lo:** GC chạy ngày càng nhiều, dừng lâu hơn, hoặc **Heap giảm rất ít sau GC**. App có thể đang thiếu Heap,
  rò rỉ bộ nhớ hoặc tạo quá nhiều object.
- **Kết quả test:** có 30 lần GC, đều là **minor GC**. Trung bình mỗi lần dừng **2.76 ms**, nên GC chưa phải vấn đề ở mức tải này.

### 5.3. HTTP Duration

Biểu đồ này cho biết **thời gian xử lý request ở phía server**, nên gần nhất với trải nghiệm của người dùng.
Nó chưa gồm thời gian truyền qua mạng đến người dùng, và **không tính request lỗi 5xx**.

| Đường | Ý nghĩa |
|---|---|
| `HTTP - AVG` | Thời gian xử lý trung bình trong 1 phút gần nhất |
| `HTTP - MAX` | Request chậm nhất trong khoảng thời gian gần đây |

- **Không nên chỉ nhìn AVG:** một số ít request rất chậm có thể bị che lấp bởi nhiều request nhanh.
  Khi test, `MAX` có lúc khoảng **108 ms** dù `AVG` cuối cùng chỉ **0.136 ms**.
- `MAX` chỉ cho biết request chậm nhất, **không cho biết có bao nhiêu request bị chậm**.
  Muốn biết rõ hơn, cần xem phân vị như p95, p99 (phải bật histogram).
- Nếu Duration và GC pause **tăng cùng lúc**, GC có thể là nguyên nhân. Nếu chỉ Duration tăng,
  cần kiểm tra thêm database, API bên ngoài hoặc thread.

### Đọc 3 biểu đồ cùng nhau

| Heap sau GC | GC | Duration | Hướng kiểm tra |
|---|---|---|---|
| Ổn định | Ngắn, ổn định | Thấp | Chưa thấy dấu hiệu bất thường |
| **Tăng dần** | **Nhiều hoặc lâu hơn** | **Tăng** | Rò rỉ bộ nhớ hoặc thiếu Heap, kiểm tra heap dump |
| Ổn định | Ngắn, ổn định | **Tăng** | Database, API bên ngoài, thread |

## 6. Kết quả kiểm chứng

Môi trường test: Grafana 12.1.1, Prometheus 3.5.0, Spring Boot chạy bằng Java 17, Docker Desktop.
Code trong repo được chạy trong một stack Docker Compose riêng, theo 2 bước: **thiếu tag**, sau đó **thêm tag và build lại**.

| Kiểm tra | Kết quả |
|---|---|
| Target `spring-app` | `up = 1` |
| Grafana tải template 4701 từ grafana.com theo ID (qua API) | Thành công, `JVM (Micrometer)` revision 10 |
| Import template vào Grafana (qua API) | Thành công |
| Thiếu tag | Ô Application trống, Prometheus trả về `"data":[]` |
| Đã thêm tag | Ô Application hiện `MD05_Session14_Homework` |
| Tạo tải trong 200 giây (sau khi thêm tag) | 117693 request, có 30 lần GC |

Kiểm thử tải chỉ để tạo số liệu cho biểu đồ, không phải để đánh giá hiệu năng của app.
Hai ảnh ở mục 4 và ảnh bên dưới được chụp tự động từ stack test bằng Microsoft Edge (chế độ headless).
Grafana trong stack này cho xem mà không cần đăng nhập nên ảnh có nút **Sign in**. Ảnh ở mục 7 được chụp
trực tiếp trên giao diện Grafana sau khi đăng nhập.

**Toàn bộ dashboard, gồm Heap, GC và HTTP Duration:**

![Toàn bộ dashboard JVM Micrometer 4701](docs/images/bai3-dashboard-day-du.png)

## 7. Lỗi thực tế: có tên app nhưng vẫn "No data"

### Hiện tượng

Khi vừa chạy stack và mở dashboard với **Last 24 hours**, ô Application **đã có** `MD05_Session14_Homework`
nhưng các panel trong ảnh vẫn báo **N/A** hoặc **No data**. Vì vậy đây **không phải lỗi thiếu tag**:

![Dashboard báo N/A và No data khi chọn Last 24 hours](docs/images/bai3-no-data-24-gio.png)

### Nguyên nhân

Với truy vấn theo khoảng thời gian, dữ liệu được tính tại các mốc cách nhau một khoảng gọi là **step**,
không phải tại mọi mẫu. Khoảng thời gian càng dài thì step thường càng lớn. Khi app vừa chạy, có thể
**chưa có mốc nào nằm sau mẫu dữ liệu đầu tiên**.

Lúc kiểm tra (17:03:49), cả 3 target đều **UP** và Prometheus đã có 12 mẫu của `process_uptime_seconds`.
Mẫu đầu tiên có lúc **17:00:56**. Truy vấn thử metric này với 2 khoảng thời gian:

| Khoảng xem | Step dùng để thử | Mốc cuối | Số điểm có dữ liệu |
|---|---|---|---|
| 24 giờ | 5 phút | 17:00:00 (trước mẫu đầu tiên) | **0** |
| 5 phút | 15 giây | 17:03:45 | **12** |

Step trong bảng được chọn để mô phỏng. Step thật của Grafana còn phụ thuộc vào độ rộng của panel và cấu hình truy vấn.

### Cách sửa và kết quả

Chọn **Last 5 minutes**, gọi `/api/hello` nhiều lần rồi bấm **Refresh**:

![Dashboard có số liệu khi chọn Last 5 minutes](docs/images/bai3-co-du-lieu-5-phut.png)

- **Heap used** là 0.52%, **Non-Heap used** là 4.66%.
- **Rate** tăng lên hơn 4 request/giây khi gọi API, rồi giảm dần.
- **Duration:** `AVG` là 1.32 ms, còn `MAX` là 10.9 ms, cao hơn khoảng 8 lần.
- `MAX` giảm từ hơn 70 ms xuống khoảng 11 ms vì đây là mức cao nhất **trong khoảng thời gian gần đây**,
  không phải từ lúc app khởi động. Khi request chậm không còn nằm trong khoảng này, `MAX` sẽ giảm.

### Cách phân biệt lỗi "No data"

| Dấu hiệu | Kiểm tra trước |
|---|---|
| Ô Application **trống** | Metric có nhãn `application` không, Prometheus đã lấy được metric của app chưa |
| Ô Application **có tên app**, gần như mọi panel đều trống | Khoảng thời gian, sau đó là ô Instance và trạng thái target |
| **Chỉ vài panel** trống | App có metric mà panel đó cần không (xem mục 4) |

## 8. Kết luận

- Dashboard 4701 có sẵn cả 5 thông số cần theo dõi, không cần tự vẽ từng biểu đồ.
- Template chỉ dùng tốt khi metric có **đúng nhãn** mà nó cần. Trước khi import, nên xem **Variables** của template.
- Ô Application trống do thiếu `management.metrics.tags.application: ${spring.application.name}`.
  Sau khi thêm, phải **build lại image**.
- "No data" có nhiều nguyên nhân. Nếu ô Application đã có tên app, hãy kiểm tra **khoảng thời gian** trước.

---

# Bài 4: Bảng điều khiển động (Variables)

## 1. Ý tưởng

Thay 3 dashboard riêng bằng **1 dashboard có menu chọn server**. Khi chọn một server, Grafana thay
`$instance` trong các truy vấn bằng server đó rồi chạy lại:

```
Chọn db-server-1:9100  →  $instance = db-server-1:9100
                       →  node_memory_MemFree_bytes{instance="db-server-1:9100"}
```

## 2. Chuẩn bị 3 server

[docker-compose.yml](docker-compose.yml) có thêm 3 container Node Exporter: `app-server-1`, `db-server-1`
và `cache-server-1`. [prometheus/prometheus.yml](prometheus/prometheus.yml) có thêm job:

```yaml
  - job_name: 'servers'
    static_configs:
      - targets:
          - 'app-server-1:9100'
          - 'db-server-1:9100'
          - 'cache-server-1:9100'
```

Prometheus tự lấy địa chỉ target làm nhãn `instance`, ví dụ `instance="app-server-1:9100"`.
Job `servers` được tách khỏi job `node` để không ảnh hưởng đến dashboard Bài 2.

> **Đây là số liệu RAM mô phỏng.** Nếu 3 Node Exporter trên cùng một máy đều đọc `/proc` thật, chúng sẽ báo
> số RAM gần như giống nhau. Vì vậy, mỗi container đọc một file `meminfo` riêng trong
> [bai4-servers/](bai4-servers/), nên đường RAM nằm ngang. Các container này chỉ bật collector `meminfo` và `uname`.
>
> Khi triển khai thật, cài Node Exporter **trên từng server** (không dùng file mô phỏng), đổi target thành
> địa chỉ của server và chỉ cho phép máy chạy Prometheus truy cập cổng 9100.

```bash
docker compose up -d
docker compose restart prometheus   # để Prometheus đọc lại prometheus.yml
```

Mở http://localhost:9090/targets, cả 3 target của job `servers` phải **UP**.

## 3. Tạo biến `instance` loại Query

1. Mở dashboard, bấm **Edit → Settings → Variables**. Với dashboard mới, bấm **Add variable**.
   Nếu đã có biến khác, bấm **New variable**.
2. **Select variable type:** chọn **Query**.
3. Phần **General**:
   - **Name:** `instance` (không có dấu `$`)
   - **Label:** `Server` (tên hiện trên dashboard)
4. Phần **Query options**:
   - **Data source:** `prometheus`
   - **Query type:** `Label values`
   - **Label:** `instance`
   - **Metric:** `node_uname_info`
   - **Label filters:** `job` `=` `servers`
5. **Sort:** chọn sắp xếp theo bảng chữ cái tăng dần.
6. **Refresh:** **On time range change**, để cập nhật danh sách khi mở dashboard hoặc đổi khoảng thời gian.
7. Tắt **Multi-value** và **Include All option**, vì mỗi lần chỉ xem một server.
8. Phần **Preview of values** phải có đủ 3 server. Quay lại dashboard rồi bấm **Save dashboard**.

Tên và vị trí các mục có thể hơi khác tùy phiên bản Grafana.

**Cách nhanh:** vào **Dashboards → New → Import**, tải lên file
[dashboards/bai4-dynamic-servers.json](dashboards/bai4-dynamic-servers.json) rồi chọn data source `prometheus`.
Dashboard này đã có sẵn biến và 2 biểu đồ RAM.

## 4. Truy vấn lấy danh sách server

**Đáp án:**

```
label_values(node_uname_info, instance)
```

- `node_uname_info` là metric do **Node Exporter** cung cấp, nên danh sách không có app Spring Boot
  hoặc chính Prometheus. `label_values(up, instance)` thì có cả những target này.
- `instance` là nhãn cần lấy giá trị.
- `label_values()` là hàm của **Grafana**, chỉ dùng cho biến. Đây **không phải hàm PromQL**, nên không chạy được
  trên giao diện Prometheus.

**Truy vấn dùng trong bài:**

```
label_values(node_uname_info{job="servers"}, instance)
```

Stack vẫn có Node Exporter của Bài 2, nên cần lọc theo job để menu chỉ có 3 server của đề:

| Phạm vi | Danh sách server |
|---|---|
| Không lọc job | `app-server-1:9100`, `cache-server-1:9100`, `db-server-1:9100`, **`node-exporter:9100`** |
| Lọc `job="servers"` | `app-server-1:9100`, `cache-server-1:9100`, `db-server-1:9100` |

### Danh sách có chỉ gồm server đang chạy không?

**Không hoàn toàn.** Với **On time range change**, `label_values()` lấy các server **có dữ liệu trong khoảng
thời gian đang xem**, kể cả server vừa dừng. Kết quả khi tắt `cache-server-1` (khoảng xem 5 phút):

| Truy vấn | Có `cache-server-1:9100` không? |
|---|---|
| Danh sách nhãn `instance` của `node_uname_info{job="servers"}` | **Có**, vì vẫn còn dữ liệu cũ |
| `up{job="servers"} == 1` | **Không** |

Giữ server vừa dừng trong menu cũng có ích, vì vẫn xem lại được số liệu trước khi server gặp sự cố.
Nếu bắt buộc chỉ hiện target mà Prometheus **scrape thành công ở lần gần nhất**, có thể dùng cách sau
(chưa thử trên giao diện Grafana):

- **Query type:** `Query result`
- **Query:** `up{job="servers"} == 1`
- **Regex:** `/instance="([^"]+)"/`

## 5. Bẫy: thay giá trị viết cứng bằng biến

**Trước**, chỉ xem được một server:

```promql
node_memory_MemFree_bytes{instance="192.168.1.10:9100"}
```

**Sau**, thay đổi theo server được chọn:

```promql
node_memory_MemFree_bytes{instance="$instance"}
```

Cập nhật biểu đồ RAM:

1. Ở panel RAM, bấm **⋮ → Edit** rồi chọn chế độ **Code**.
2. Thay truy vấn cũ bằng truy vấn có `$instance`.
3. Đặt **Title** là `RAM còn trống - $instance`, để biết biểu đồ đang hiện server nào.
4. Giữ **Unit** là **Data → bytes(SI)** như Bài 2.
5. Bấm **Run queries**, quay lại dashboard, thử đổi server rồi bấm **Save dashboard**.

### Lỗi thường gặp

| Cách viết | Vấn đề |
|---|---|
| `{instance=$instance}` | Thiếu dấu nháy kép nên **sai cú pháp PromQL** |
| `{instance="instance"}` | Thiếu dấu `$` nên tìm server có tên là `instance` |
| `{instance="$instance:9100"}` | Giá trị của biến **đã có cổng**, nên thành `db-server-1:9100:9100` |
| `{instance="$Instance"}` | Tên biến **phân biệt chữ hoa, chữ thường** |

`$instance` và `${instance}` đều dùng được. Nên dùng `${instance}` khi có chữ viết liền sau tên biến.

### Nếu muốn chọn nhiều server

Khi bật **Multi-value** hoặc **Include All option**, phải dùng **`=~`** (khớp theo biểu thức chính quy):

```promql
node_memory_MemFree_bytes{instance=~"$instance"}
```

Khi chọn nhiều server, Grafana nối các giá trị bằng dấu `|`. Thử với chuỗi có dạng tương tự trên Prometheus:

| Điều kiện lọc | Kết quả |
|---|---|
| `instance="(app-server-1:9100\|db-server-1:9100)"` | **Không có dữ liệu**, vì `=` tìm đúng nguyên chuỗi này |
| `instance=~"(app-server-1:9100\|db-server-1:9100)"` | Có dữ liệu của **cả 2 server** |

(Dấu `\` trong bảng chỉ để hiển thị ký tự `|`, không phải một phần của truy vấn.)

Bài này chỉ chọn một server mỗi lần nên dùng `=`.

## 6. Kết quả kiểm chứng

Stack được chạy trong một project Docker Compose riêng, với Grafana 12.1.1 và Prometheus 3.5.0.
Dashboard được import qua API. Cả 3 target của job `servers` đều có `up = 1` trước khi thử tắt server.

| Server được chọn | `MemFree` (mô phỏng) | Hiển thị trên dashboard |
|---|---|---|
| `app-server-1:9100` | 1228800000 bytes | **1.23 GB** |
| `db-server-1:9100` | 614400000 bytes | **614.40 MB** |
| `cache-server-1:9100` | 307200000 bytes | **307.20 MB** |

Khi đổi server, **tiêu đề, biểu đồ và số RAM** đều thay đổi trong cùng một dashboard.
Với Unit `bytes(SI)`, Grafana tự chọn MB hoặc GB như ở Bài 2.

### Ảnh chụp trực tiếp trên Grafana

Các ảnh sau được chụp trên giao diện Grafana sau khi đăng nhập. Số RAM vẫn là **số liệu mô phỏng** như mục 2.

**Menu Server có đủ 3 server, đang chọn `app-server-1` (1.23 GB):**

![Menu Server có đủ 3 server](docs/images/bai4-thuc-te-menu-server.png)

**Chuyển sang `db-server-1` (614.40 MB):**

![Dashboard khi chọn db-server-1](docs/images/bai4-thuc-te-db-server-1.png)

**Chuyển sang `cache-server-1` (307.20 MB):**

![Dashboard khi chọn cache-server-1](docs/images/bai4-thuc-te-cache-server-1.png)

Menu không có `node-exporter:9100` của Bài 2 vì truy vấn của biến đã lọc `job="servers"`.

### Ảnh chụp tự động từ stack test

Các ảnh sau được chụp tự động bằng Microsoft Edge (chế độ headless). Mỗi server được chọn qua tham số URL
`var-instance`, ví dụ `?var-instance=db-server-1:9100`. Grafana trong stack test cho xem mà không cần đăng nhập
nên ảnh có nút **Sign in**.

**Chọn `app-server-1`:**

![RAM còn trống của app-server-1](docs/images/bai4-app-server-1.png)

**Chọn `db-server-1`:**

![RAM còn trống của db-server-1](docs/images/bai4-db-server-1.png)

**Chọn `cache-server-1`:**

![RAM còn trống của cache-server-1](docs/images/bai4-cache-server-1.png)

## 7. Kết luận

- Biến `instance` loại **Query** lấy danh sách server bằng `label_values(node_uname_info, instance)`.
- Thay địa chỉ viết cứng bằng `{instance="$instance"}` để dùng **1 dashboard cho nhiều server**.
- Chọn một server thì dùng `=`, chọn nhiều server thì phải dùng `=~`.
- Khi thêm server, chỉ cần thêm target vào job `servers` và cho Prometheus đọc lại cấu hình.
  Sau khi Prometheus lấy được dữ liệu, tải lại dashboard để cập nhật menu, không cần tạo dashboard mới.
