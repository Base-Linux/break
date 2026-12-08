# break

Absolute Studios bünyesindeki **baseOS** projesi için geliştirilen özel bir `pacman` çatalı (fork) ve paket yöneticisi.

## ✨ Özellikler

- **baseOS Optimizasyonu:** baseOS sistem mimarisi ve depo yapısıyla tam uyumlu çalışır.
- **Yüksek Performans:** Hızlı bağımlılık çözümleme ve paket kurulumu sağlar.
- **Pacman Uyumluluğu:** Standart `pacman` komutları ve yapılandırma dosyalarıyla geriye dönük uyumludur.

## 🚀 Kurulum

### PKGBUILD ile Derleme ve Kurulum

Depoyu klonladıktan sonra `makepkg` kullanarak doğrudan derleyip kurabilirsiniz:

```bash
git clone https://github.com/Base-Linux/break
cd break
makepkg -si
```

## 🛠️ Kullanım

Paket veritabanını güncellemek ve sistemi yükseltmek için:
```bash
sudo break -Syu
```

Yeni bir paket kurmak için:
```bash
sudo break -S <paket-adi>
```

Bir paketi kaldırmak için:
```bash
sudo break -Rns <paket-adi>
```

Paket arama için:
```bash
break -Ss <anahtar-kelime>
```

## 🤝 Katkıda Bulunma

Katkılarınız projeyi daha iyi hale getirmemize yardımcı olur. Hata bildirimleri için **Issue** açabilir veya geliştirmeleriniz için **Pull Request** gönderebilirsiniz.

## 📄 Lisans

Bu proje [GPL-2.0](LICENSE) lisansı altında lisanslanmıştır.

---
*Absolute Studios tarafından **baseOS** için geliştirilmiştir.*
