# GFN12 0.4.0 - moc 2a (mo phien choi, chon may chu, thu vien)

Client GeForce NOW khong chinh thuc cho iOS 12 (arm64), viet lai theo mo ta giao thuc cua du an OpenNOW (MIT).

## Chuc nang hien co
- Dang nhap bang device code (QR / ma + nut mo trang xac nhan), luu phien trong Documents/session.json
- Lam moi token, dang xuat (chi xoa token tren may)
- Tai danh muc game cong khai (khong can dang nhap) + tim kiem
- Log tren man hinh va trong Documents/gfn12.log

## Build (khong can Mac)
Day toan bo noi dung thu muc nay len repo GitHub public, giu nguyen `.github`. Workflow **Build deb** se build va dang file `.deb` len **Releases**.
Cai: chep deb vao iPad, `dpkg -i <file>.deb` roi `uicache`.

- Cham vao game -> mo phien that qua CloudMatch (che do WebRTC), hien hang cho, ghi log ket noi/signaling
- Nut "Dung phien choi" (DELETE phien). Phien chua dung duoc nho qua lan mo app
- Ban day du phan hoi luu o Documents/last_session.json (co thong tin nhay cam)

- "Thu vien cua toi": game ban so huu/da danh dau own, lay bang truy van co xac thuc; ID mo phien = variant da chon (khac ID Steam cua danh sach cong khai)
- "May chu": chon zone theo hang cho (nguon api.printedwaste.com, du phong: vung chinh thuc tu serverInfo), luu o Documents/zone.txt

## Chua co (moc 2b tro di)
Signaling WebSocket, WebRTC video/audio, input.
