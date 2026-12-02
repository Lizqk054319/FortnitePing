<p align="center"><img src="assets/ZoraUP.png" width="96" alt="ZoraUP"></p>

# ZoraUP

Aplikacja dla Windows 10 i 11, która wykrywa i poprawia rzeczy zwiększające **ping** i **opóźnienie (input lag)** w Fortnite.

## Pobieranie

Wejdź w zakładkę **[Releases](../../releases/latest)** i pobierz:

- **`ZoraUP-Setup.exe`** – instalator (skrót w menu Start i na pulpicie, odinstalowanie przez Ustawienia Windows). Polecane.
- **`ZoraUP.exe`** – wersja przenośna, bez instalacji.

> Program nie ma płatnego podpisu cyfrowego, więc Windows może pokazać okno „System Windows ochronił ten komputer”. Kliknij **Więcej informacji → Uruchom mimo to**.

## Co potrafi

**Monitor na żywo** – ping do serwerów Fortnite i do routera co sekundę, jitter, utrata pakietów, skoki, wykres.

**Skaner (szybki ~40 s / pełny ~2 min)** – ponad 60 testów:

| Obszar | Co sprawdza |
|---|---|
| Sieć | kabel/Wi-Fi, prędkość karty, VPN, boostery, DNS, plik hosts, proxy, MTU, ruch w tle |
| Wi-Fi | sygnał, pasmo 2,4/5 GHz, zatłoczenie kanału, standard (Wi-Fi 4/5/6), oszczędzanie energii karty |
| Trasa (pełny skan) | śledzenie trasy – *gdzie* rośnie ping (dom / dostawca / dalej), porównanie wszystkich regionów, test pod obciążeniem (bufferbloat, ocena A+–F), CGNAT |
| Komputer | CPU, RAM, single channel, plan zasilania, limit mocy procesora, bateria, autostart, restart, aktualizacje, plik stronicowania |
| Grafika | sterownik (wiek), temperatura i obciążenie GPU (NVIDIA), pamięć karty, odświeżanie monitora, dwie karty w laptopie |
| Windows | tryb gry, nagrywanie w tle, optymalizacje gier w oknie, akceleracja myszy, HAGS, izolacja rdzenia |
| Fortnite | VSync, limit FPS, tryb okna, tryb renderowania, ciężkie ustawienia grafiki, dysk SSD/HDD, miejsce, log ostatniej sesji (zerwania połączenia, przycięcia, region), awarie, tryby zgodności |
| Bezpieczeństwo | koparki kryptowalut, programy z folderu tymczasowego, stan antywirusa |
| Pliki | pliki tymczasowe, raporty awarii, stare logi, pamięć shaderów |

**Automatyczne poprawki** (zawsze pytają o zgodę, z kopią i przyciskiem *Cofnij zmiany*): plan zasilania, tryb gry, nagrywanie w tle, Fortnite na mocniejszej karcie graficznej, optymalizacje gier w oknie, ustawienia Fortnite (VSync, FPS, pełny ekran, grafika pod rywalizację), oszczędzanie energii karty sieciowej i Wi-Fi, limit mocy procesora, zamykanie programów w tle, czyszczenie plików tymczasowych.

Funkcji bezpieczeństwa (antywirus, izolacja rdzenia) ZoraUP nigdy nie wyłącza – tylko informuje.

## Budowanie

Wszystko buduje się automatycznie przez GitHub Actions (`.github/workflows/build.yml`) na serwerze z Windows:

1. sprawdzenie składni silnika `src/ZoraUP.ps1`,
2. autotest skanera i poprawek na prawdziwym Windows,
3. kompilacja `ZoraUP.exe` (launcher `launcher/Program.cs` z wbudowanym silnikiem, kompilator `csc.exe` z .NET Framework),
4. autotest gotowego `ZoraUP.exe`,
5. instalator Inno Setup (`installer/ZoraUP.iss`),
6. publikacja w Releases jako wersja z pliku `VERSION`.

Nowe wydanie: zmień numer w pliku `VERSION` (np. `4.0.1`) i wypchnij zmiany na `main`.

## Struktura

```
src/ZoraUP.ps1          silnik aplikacji (interfejs + skaner + poprawki)
launcher/Program.cs     ZoraUP.exe – uruchamia silnik bez okna konsoli
launcher/app.manifest   manifest Windows
installer/ZoraUP.iss    instalator
assets/                 ikona
```
