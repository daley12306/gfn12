# GFN12 - moc 0 (khung ung dung)

Client GeForce NOW khong chinh thuc cho iOS 12 (arm64). Day la khung ung dung + quy trinh build, chua co chuc nang GeForce NOW.

## Cach build bang GitHub Actions (khong can Mac)
1. Tao repo moi tren GitHub (public de dung macOS runner mien phi).
2. Upload toan bo noi dung thu muc nay len repo (giu nguyen cau truc, ke ca thu muc `.github`).
3. Vao tab **Actions** -> workflow **Build deb** -> doi chay xong (vai phut).
4. Tai artifact **gfn12-deb**, giai nen duoc file `.deb`.
5. Chep vao iPad (Filza / SSH) va cai: `dpkg -i com.daley.gfn12_0.1.0_iphoneos-arm.deb` roi `uicache`.

## Kiem tra
Mo app GFN12, bam "Kiem tra ket noi HTTPS". Gui lai noi dung log (hoac file `Documents/gfn12.log`).
