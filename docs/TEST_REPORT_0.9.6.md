# KosaEdit 0.9.6 (25) — raport weryfikacji

Data: 14 października 2026. Zakres wydania: układ dolnych/bocznych paneli LTC i Network server, równe kafelki wyjść miksera oraz uruchamianie zapisu Capture.

## Naprawy

**LTC i Network server.** Panele wybierają poziomy układ przy szerokości co najmniej 430 pkt lub przy szerokości co najmniej 320 pkt i wysokości nie większej niż 180 pkt. Dzięki temu typowe dolne panele 330/360×110 pkt mają przyciski i wybór źródła obok statusu/timecodu. Wąskie boczne panele zachowują pionowy układ i przewijanie. Ikony kompaktowych akcji mają przetłumaczone podpowiedzi oraz etykiety dostępności, a aktywne Follow/monitor są oznaczone kolorem. Odczyt LTC nadal korzysta z niezależnego natywnego zegara, bez obserwowania każdej klatki przez cały workspace.

**Wyjścia miksera.** Wszystkie kafelki Program, Preview i AUX mają 84 pkt wysokości. Nazwa ma dwie linie i pełną podpowiedź. Osobny zarezerwowany wiersz mieści REC oraz ikonę trwającego przejścia; ich obecność nie zmienia wymiarów kafelka. Kolumny adaptacyjnego gridu różnią się najwyżej o jeden punkt zaokrąglenia do pikseli.

**Capture.** Nagrywanie było blokowane w trzech miejscach przez wymaganie audio: przycisk, AppStore i recorder. Kamera/USB bez wybranego wejścia dźwięku zapisuje teraz prawdziwy MOV tylko z wideo. Ustawienie `No audio · video only` pozwala jawnie wyłączyć audio także dla źródła, które je dostarcza; wybór jest zapisywany z projektem. Przy wybranym lub osadzonym audio recorder nadal wymaga prawidłowych próbek obu ścieżek i zgłasza utratę dźwięku. Status, nazwa przycisku, opis pliku i watchdog odpowiadają rzeczywistemu trybowi. Nieaktywne Capture informuje o potrzebie uruchomienia przechwytywania przed REC. Zapis nie nadpisuje istniejących plików. SavePanel i spóźnione odpowiedzi start/stop/status/error sprawdzają sesję dokumentu, również przy ponownym otwarciu tego samego UUID.

## Testy programowe

**2605 kontroli programowych zaliczonych, 0 błędów.** Skupione powtórki nie są doliczane drugi raz.

| Zestaw | Zaliczone | Dowód |
| --- | ---: | --- |
| Core | 359 | [log](qa/2026-10-14-v0.9.6/core.log) |
| AppStore | 307 | [log](qa/2026-10-14-v0.9.6/appstore.log) |
| Natywny workspace PL/EN | 859 | [log](qa/2026-10-14-v0.9.6/workspace-host.log) |
| Dolne/boczne panele, kafelki oraz Capture PL/EN | 1016 | [log](qa/2026-10-14-v0.9.6/status-panels.log) |
| Rzeczywiste pliki Capture MOV | 25 | [log](qa/2026-10-14-v0.9.6/capture-recording.log) |
| Capture preview | 10 | [log](qa/2026-10-14-v0.9.6/capture-preview.log) |
| Ustawienia projektu | 29 | [log](qa/2026-10-14-v0.9.6/project-configuration.log) |

Macierz paneli obejmuje rzeczywistą geometrię i przewijanie przy szerokościach 160–680 pkt, małe wysokości 110/120 pkt i boczne warianty 240/360×320 pkt. Obraz pobranego TC jest renderowany w prywatnym oknie, które nigdy nie zostało pokazane. 1016 obejmuje 894 kontrole LTC/network, 36 kontroli równych kafelków i 86 kontroli Capture; nie dodaje się ich ponownie.

Testy recorderów tworzą i ponownie dekodują MOV z H.264, HEVC i ProRes 422: bez audio mają 25 klatek i zero ścieżek dźwięku. Sprawdzono jawny tryb bez audio, roundtrip ustawienia i zgodność starszego pustego DTO, ignorowanie niechcianych próbek audio, ciągłe wideo bez błędnego timeoutu dźwięku oraz brak wideo przy starcie. Dotychczasowe A/V, channel mapping, bezpieczeństwo dysku, formaty, timestamps i finalizacja nadal przechodzą. Osiem nowych przypadków AppStore obejmuje uruchomienie video-only, bramki pracy, no-overwrite i odrzucanie odpowiedzi starej sesji dokumentu. Trzy z nich kontrolują opóźnione zatrzymanie Capture: poprawne zakończenie, ponowne otwarcie tego samego UUID oraz start nowej sesji Capture w tym samym dokumencie.

Natywna kontrola Capture sprawdza rzeczywiste przekazywanie `isEnabled` do kontrolki testowej oraz osobno renderuje niezmodyfikowany widok produkcyjny. Nie twierdzi, że zweryfikowano niewidoczny w tych oknach wirtualny AX tree. Ostatnia zmiana tekstu idle oraz utrzymanie stanu DisclosureGroup przy resize nie zmieniają sprawdzonych bramek ani domyślnych rasterów. Późniejsza ochrona STOP Capture jest potwierdzona osobnym pełnym przebiegiem AppStore; końcowy release zawiera wszystkie te zmiany.

Core uruchomiono z flagami runnera projektu wskazującymi `Testing.framework` oraz ścieżki bibliotek Command Line Tools; ten zestaw zakończył się wynikiem 359/0.

## Zakres potwierdzenia

Testy używają bezczynnych adapterów, syntetycznych oryginalnych sample buffers, prywatnych preferencji oraz niepokazywanych okien. Nie otwierano prawdziwego ATEM, audio/capture, nie żądano uprawnień kamery/mikrofonu/AX, nie zmieniano schowka ani systemowych urządzeń. Nie aktywowano i nie restartowano aplikacji użytkownika z bieżącym projektem. Odbiór fizycznej karty oraz długości nagrania pozostaje w [planie prób](ACCEPTANCE.md).

## Dokumentacja i pakiet

Końcowy pakiet `build/KosaEdit.app` ma wersję **0.9.6 (25)**, architekturę **arm64** i minimum **macOS 14.0**. Końcowy release build zakończył się bez błędów i ostrzeżeń. Podpis przeszedł `codesign --verify --deep --strict`; wszystkie sekcje kodu/danych Mach-O odpowiadają końcowemu binarium builda. SHA-256 podpisanego pliku wykonywalnego: `e7f94dd60fa4b936e1a42c7ef819f63f92760be35cd144619e5d80f4ae695062`.

Weryfikacja potwierdziła **347 zamrożonych plików źródłowych/konfiguracyjnych**, niezmienność dokumentacji, zatwierdzoną ikonę 3D i zgodność źródłowych JSON z zasobami aplikacji oraz `Localizable.strings`: **1233 klucze w każdym języku**.

Sześć PDF-ów w pakiecie ma identyczne hashe jak pliki `output/pdf`. Instrukcja PL ma 63 strony, EN 62; Companion oraz dziennik zmian po 17 stron w każdym języku, razem **193 strony**. **296 kontroli PDF zaliczonych, bez błędów**; przejrzano wszystkie arkusze kontaktowe i nowe strony w pełnej rozdzielczości. Historia wcześniejszych wydań pozostała zachowana.

[Komplet hashy i kontrola pakietu](qa/2026-10-14-v0.9.6/package-content.json), [log pakowania](qa/2026-10-14-v0.9.6/package-build.log), [macierz testów](qa/2026-10-14-v0.9.6/regression-summary.json), [przegląd dokumentacji](qa/2026-10-14-v0.9.6/documentation-review.md), [kontrole PDF](qa/2026-10-14-v0.9.6/documentation-summary.json).

Przed użyciem nowej wersji zapisz bieżący projekt, zamknij aplikację i uruchom końcowy pakiet ręcznie. Wydanie przygotowano bez przerywania sesji użytkownika.
