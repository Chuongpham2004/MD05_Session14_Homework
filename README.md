# Bài 1: Kết nối Grafana với Prometheus

## 1. Cấu hình Docker Compose

Hệ thống có 2 service trong [docker-compose.yml](docker-compose.yml):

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
