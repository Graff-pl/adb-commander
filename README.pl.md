# ADB Commander

ADB Commander to dwupanelowy menedżer plików dla macOS. Kopiuje pliki między Makiem a telefonem z Androidem przez kabel USB. Układ wzorowany jest na Midnight Commanderze, a interfejs jest natywny dla macOS.

- **Lewy panel:** pliki na Macu.
- **Prawy panel:** całe drzewo plików telefonu od `/`, tak jak w Device Explorer w Android Studio.
- **Operacje:** podgląd, edycja, kopiowanie, przenoszenie, usuwanie, nowy katalog i zmiana nazwy. Uruchamia się je przeciąganiem, przyciskami na dolnym pasku, klawiszami F3-F8 albo skrótami z menu.
- **Pliki z telefonu otwiera się bezpośrednio.** Aplikacja pobiera kopię, otwiera ją w programie na Macu i każdą zapisaną zmianę wysyła z powrotem na telefon.
- **adb jest wbudowane.** Nie trzeba instalować Android Studio ani Android SDK.

![ADB Commander: pliki Maca w lewym panelu, drzewo plików telefonu w prawym panelu](docs/screenshots/ADB-Commander-PL.png)

**[Pobierz najnowszą wersję (DMG)](https://github.com/kkniekrasz/adb-commander/releases/latest)**

English version: [README.md](README.md).

## Wymagania

- macOS 14 Sonoma lub nowszy, na Apple silicon albo Intel.
- Telefon z Androidem z włączonym **debugowaniem USB** oraz kabel USB do transmisji danych. Kabel tylko do ładowania nie wystarczy.

## Instalacja

1. Pobierz plik `ADB-Commander-<wersja>.dmg` z [najnowszego wydania](https://github.com/kkniekrasz/adb-commander/releases/latest). Plik jest na liście **Assets** na dole strony wydania.
2. Otwórz pobrany plik.
3. Przeciągnij **ADB Commander** na katalog **Applications** (Programy).
4. Wysuń obraz dysku.

### Pierwsze uruchomienie: aplikacja nie jest notaryzowana

Aplikacja ma podpis ad hoc, a nie podpis Apple Developer ID. Przy pierwszym otwarciu kopii pobranej z internetu macOS ją zablokuje i pokaże komunikat *Nie można otworzyć „ADB Commander”*. Aplikację można dopuścić na jeden z dwóch sposobów:

- **Ustawienia systemowe:** spróbuj raz otworzyć aplikację. Następnie otwórz **Ustawienia systemowe → Prywatność i ochrona**, przewiń do komunikatu o ADB Commander, kliknij **Otwórz mimo to** i potwierdź hasłem.
- **Terminal:** usuń atrybut kwarantanny, a potem otwórz aplikację normalnie:

  ```sh
  xattr -dr com.apple.quarantine "/Applications/ADB Commander.app"
  ```

Robisz to raz dla każdej zainstalowanej wersji.

## Przygotowanie telefonu

1. W telefonie otwórz **Ustawienia → Informacje o telefonie** i stuknij 7 razy w **Numer kompilacji**. Odblokujesz w ten sposób **Opcje programistyczne**. W części telefonów numer kompilacji jest w sekcji **Informacje o oprogramowaniu**.
2. Otwórz **Ustawienia → System → Opcje programistyczne** i włącz **Debugowanie USB**.
3. Podłącz telefon do Maca i odblokuj ekran.
4. Zaakceptuj okno **Zezwolić na debugowanie USB?**. Zaznacz **Zawsze zezwalaj na tym komputerze**, żeby telefon nie pytał przy każdym podłączeniu.

Dopóki telefon nie jest gotowy, panel telefonu podaje następny krok. Dotyczy to stanów: brak telefonu, brak autoryzacji tego Maca, telefon offline. Telefon autoryzowany wcześniej działa także przy zablokowanym ekranie.

## Obsługa

Aktywny panel ma niebieską ramkę. **Tab** przełącza panele. Kliknięcie w panel też go aktywuje.

**Poruszanie się po drzewie:**
- Katalog rozwija się trójkątem obok nazwy, podwójnym kliknięciem albo klawiszami → / ←.
- **Przejdź do katalogu** (⇧⌘G) przechodzi do wpisanej ścieżki. Przykłady: `/sdcard/DCIM` w telefonie, `~/Downloads` na Macu.
- Po stronie Maca lista u góry zmienia katalog główny drzewa. **Wybierz katalog główny…** pozwala wskazać dowolny katalog. Domyślny katalog główny to katalog domowy.
- Po podłączeniu telefonu panel otwiera `/sdcard`. To pamięć współdzielona z katalogami DCIM, Download, Pictures i podobnymi.

**Gdzie trafiają kopiowane pliki:** celem jest katalog zaznaczony w *drugim* panelu. Jeśli zaznaczony jest tam plik, celem jest katalog, w którym ten plik leży. Jeśli po stronie telefonu nic nie jest zaznaczone, celem jest `/sdcard`.

### Skróty klawiszowe

| Operacja | Klawisz funkcyjny | Skrót z menu |
|---|---|---|
| Otwórz w domyślnej aplikacji (katalog: rozwiń lub zwiń) | Return | ⌘O, ⌘↓ |
| Podgląd w Quick Look | F3 | ⌘Y |
| Edytuj w domyślnym edytorze tekstu | F4 | |
| Kopiuj do drugiego panelu | F5 | ⇧⌘C |
| Przenieś do drugiego panelu | F6 | ⇧⌘M |
| Nowy katalog | F7 | ⇧⌘N |
| Usuń | F8 | ⌘⌫ |
| Zmień nazwę | ⇧F6 | |
| Przełącz panel | Tab | |
| Odśwież | | ⌘R |
| Pokaż ukryte pliki | | ⇧⌘. |
| Przejdź do katalogu | | ⇧⌘G |
| Ustawienia | | ⌘, |

Na klawiaturze MacBooka klawisze F mogą domyślnie sterować jasnością i głośnością. Przytrzymaj wtedy **fn** albo włącz **Ustawienia systemowe → Klawiatura → Skróty klawiszowe → Klawisze funkcyjne → Używaj klawiszy F1, F2 itd. jako standardowych klawiszy funkcyjnych**.

### Otwieranie i edycja plików

**Return** albo podwójne kliknięcie otwiera zaznaczony plik w domyślnej aplikacji, tak jak `open` w Terminalu. **F4** otwiera go w domyślnym edytorze tekstu. **F3** pokazuje go w Quick Look. Na katalogu Return rozwija go albo zwija.

Pliku z telefonu nie da się otworzyć bezpośrednio, więc aplikacja najpierw pobiera kopię do `~/Library/Caches/pl.graff.ADBCommander/RemoteFiles/`. Pobieranie dużego pliku trwa tyle, co kopiowanie, a w oknie postępu jest przycisk Anuluj. Dopóki aplikacja działa, sprawdza kopię co sekundę. Około dwóch sekund po zapisaniu wysyła ją z powrotem na telefon i pokazuje na dolnym pasku "Wysłano na telefon".

- Jeśli plik na telefonie zmienił się albo został usunięty po otwarciu, aplikacja pyta przed nadpisaniem: **Wyślij na telefon** albo **Nie wysyłaj**.
- Jeśli wysłanie się nie powiedzie, np. po odłączeniu kabla, aplikacja pokaże błąd. Zapisz plik ponownie, aby ponowić wysyłanie.
- Zmiany zapisane po zamknięciu ADB Commander nie zostaną wysłane. Przy zamykaniu aplikacja usuwa kopie.

### Język

Aplikacja jest dostępna po angielsku i po polsku. Domyślnie używa języka systemu macOS. Aby wybrać język, otwórz **Ustawienia** (⌘,) i wybierz go w polu **Język**. Aplikacja uruchomi się ponownie w nowym języku. Jeśli trwa operacja, aplikacja najpierw zapyta, bo ponowne uruchomienie ją przerywa.

### Przeciąganie

- Przeciągnięcie elementów z jednego panelu do drugiego kopiuje je. Z wciśniętym **⌘** elementy zostaną przeniesione.
- Upuszczenie na katalog kopiuje do tego katalogu. Upuszczenie na plik kopiuje do katalogu, w którym ten plik leży.
- Pliki z Findera można przeciągać do panelu telefonu.
- Pliki z panelu Maca można przeciągać do Findera i innych aplikacji. Przeciąganie z panelu telefonu do Findera nie jest obsługiwane.

### Kopiowanie i przenoszenie

- Przed startem aplikacja prosi o potwierdzenie i pokazuje katalog docelowy.
- Okno postępu pokazuje bieżący plik, liczbę plików i ilość danych. **Anuluj** przerywa operację i usuwa częściowo skopiowany plik.
- Jeśli element o tej samej nazwie już istnieje w celu, aplikacja pyta, co zrobić: **Zastąp**, **Pomiń**, **Zastąp wszystkie**, **Pomiń wszystkie** albo **Anuluj**.
- **Przenieś** sprawdza rozmiar każdego skopiowanego pliku. Źródło usuwa dopiero po skopiowaniu całego elementu.
- Jeśli operacja zakończy się błędami, pominięciami albo anulowaniem, raport wymienia każdą ścieżkę razem z przyczyną.

### Usuwanie

- **W telefonie usuwanie jest trwałe.** Telefon nie ma Kosza. Aplikacja najpierw prosi o potwierdzenie.
- Na Macu usunięte elementy trafiają do Kosza.

### Znane ograniczenia

- Dowiązania symboliczne wewnątrz kopiowanego katalogu są pomijane i wymieniane w raporcie. Aplikacja nie kopiuje plików, na które wskazują. Dowiązanie do katalogu zaznaczone bezpośrednio jest kopiowane jako ten katalog.
- Android nie przyjmuje nazw plików ze znakiem nowej linii. Taki plik jest zgłaszany jako "Brak uprawnień".
- Każdy plik to osobne wywołanie `adb push` lub `adb pull`. Duża liczba małych plików kopiuje się więc z prędkością około 5-8 plików na sekundę. Duże pliki przesyłają się z prędkością łącza USB.
- Katalogi chronione przez Androida, np. `/data` albo katalogi innych aplikacji w `/sdcard/Android/data`, mają ikonę kłódki. Bez roota nie da się ich otworzyć.

## Które adb jest używane

ADB Commander sprawdza te lokalizacje w podanej kolejności:

1. Ścieżka ustawiona w **Ustawieniach** (⌘,). Zmiana działa po ponownym uruchomieniu aplikacji.
2. `$ANDROID_HOME/platform-tools/adb` albo `$ANDROID_SDK_ROOT/platform-tools/adb`. Aplikacja uruchomiona z Findera albo z Docka nie widzi zmiennych ustawionych w profilu powłoki. Te ścieżki działają więc tylko po uruchomieniu aplikacji z terminala (`open -a "ADB Commander"`).
3. `~/Library/Android/sdk/platform-tools/adb`, czyli lokalizacja używana przez Android Studio.
4. `/opt/homebrew/bin/adb` i `/usr/local/bin/adb` (Homebrew).
5. adb wbudowane w aplikację (`ADB Commander.app/Contents/Helpers/adb`).

Jeśli serwer adb już działa, aplikacja wybiera pierwsze adb z tej listy, którego wersja protokołu zgadza się z serwerem. W przeciwnym razie wybiera pierwsze adb z listy, które się uruchamia. W efekcie aplikacja woli adb już zainstalowane w systemie. Dzięki temu używa tego samego serwera adb co Android Studio, scrcpy i polecenie `adb` w terminalu.

**Konflikt wersji.** W danej chwili może działać tylko jeden serwer adb. Jeśli działa już serwer w innej, niezgodnej wersji, np. uruchomiony przez stare SDK, panel telefonu o tym informuje i wymienia znalezione kopie adb. Aplikacja nigdy sama nie zatrzymuje cudzego serwera. Masz dwie możliwości:

- **Wybierz adb…**: wskaż adb zgodne z działającym serwerem;
- **Uruchom ponownie serwer adb…**: działający serwer zostanie zatrzymany, a nowy uruchomiony z pierwszym adb z listy powyżej. Inne narzędzia, które używały starego serwera, stracą połączenie. Jeśli w trakcie kopiowania inne narzędzie zastąpi serwer, kopiowanie zatrzyma się z komunikatem, zamiast walczyć o serwer.

## Android File Transfer, Pobieranie obrazów i adb

Z połączenia USB telefonu może naraz korzystać tylko jeden program:

- Dopóki dowolny serwer adb jest połączony z telefonem, **Android File Transfer nie połączy się z telefonem**. Żeby wrócić do Android File Transfer, wykonaj `adb kill-server`.
- Gdy telefon jest w trybie "Przesyłanie plików" (MTP), interfejs MTP może przejąć systemowy proces `ptpcamerad` (Pobieranie obrazów). ADB Commander używa adb, a nie MTP, więc to mu nie przeszkadza.

## Budowanie ze źródeł

Wymagania: Xcode 26 lub nowszy (Swift 6.2 lub nowszy). Zarówno komputer, na którym budujesz, jak i zbudowana aplikacja wymagają macOS 14 lub nowszego.

```sh
git clone <adres-repozytorium> adb-commander
cd adb-commander
scripts/fetch-adb.sh      # pobiera Platform-Tools 37.0.0, sprawdza SHA-256, wypakowuje adb do vendor/adb/
scripts/build-app.sh      # uniwersalny build release -> build/ADB Commander.app
scripts/make-dmg.sh       # obraz dysku -> dist/ADB-Commander-<wersja>.dmg (układ okna ustawia przez Findera; macOS raz zapyta o zgodę na sterowanie Finderem)
scripts/make-icon.sh      # odtwarza Resources/AppIcon.svg i AppIcon.icns (wymaga rsvg-convert)
scripts/make-dmg-background.sh  # odtwarza Resources/dmg-background.svg i .tiff (wymaga rsvg-convert)
```

Żeby otworzyć projekt w Xcode, wykonaj `xed .` w katalogu projektu i wybierz schemat **ADBCommander**. Wersja uruchomiona z Xcode nie ma wbudowanego adb, więc używa adb z Android SDK.

### Testy

```sh
swift test                                              # testy jednostkowe; testy na telefonie są pomijane
ADB_COMMANDER_TEST_SERIAL=<numer> swift test --filter AdbCommanderIntegrationTests
ADB_COMMANDER_TEST_SERIAL=<numer> ADB_COMMANDER_TEST_LARGE=1 swift test --filter AdbCommanderIntegrationTests
```

- `<numer>` to pierwsza kolumna wyniku `adb devices`.
- Testy integracyjne zapisują w telefonie wyłącznie w `/sdcard/adb-commander-test/`. Mechanizm sandbox odrzuca każdy zapis poza tym katalogiem.
- `ADB_COMMANDER_TEST_LARGE=1` dodaje test z plikiem większym niż 2 GB. Test wymaga około 2,5 GB wolnego miejsca w telefonie i na Macu.

## Licencja

ADB Commander jest udostępniany na licencji Apache License 2.0. Pełny tekst jest w pliku [LICENSE](LICENSE).

Wbudowane `adb` pochodzi z Android SDK Platform-Tools i również jest na licencji Apache License 2.0. Jego plik NOTICE jest dołączony do aplikacji. Można go przeczytać w menu **ADB Commander → Licencje i podziękowania**.
