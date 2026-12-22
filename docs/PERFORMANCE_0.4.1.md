# KosaEdit 0.4.1 — płynność i wydajność

Data: 12 października 2026. Apple Silicon, macOS, kompilacja produkcyjna. Wersja 0.4.1, build 5.

## Wprowadzone zmiany

- Układ timeline, rzędów kamer/wyjść, projekcja setlisty, krawędzie markerów i sąsiedzi ujęć są indeksowane po zmianie projektu. Odczyt zegara korzysta z gotowych danych.
- Wskaźnik timeline i podążanie za nim działają w osobnej, lekkiej warstwie AppKit. Hostowana zawartość SwiftUI aktualizuje się po edycji, zmianie wyboru, aktywnego ujęcia, mediów, języka lub opcji widoku. Gesty nieruchomych ujęć i markerów pomijają obliczenia kolizji i magnesu.
- AppStore pamięta walidację, posortowane ujęcia, źródła i markery. Każda zmiana projektu unieważnia cache. Wyszukiwanie następnego ujęcia Program i aktywnych ujęć korzysta z indeksów.
- Obraz capture oraz miernik LTC mają własne obserwowane modele. Ich odświeżanie obejmuje odpowiedni element interfejsu. Daty kolejnych odczytów miksera są sprawdzane przez panel statusu co sekundę.
- Kolejki wyświetlania zegara, poziomu audio i obrazu zachowują najnowszy stan oraz najwyżej jeden oczekujący callback. Polecenia, logi i zdarzenia REC przechodzą osobno, w kolejności.
- Zapis awaryjny wykonuje walidację, JSON i zapis atomowy na kolejce utility, po 350 ms bez dalszych zmian. Zamknięcie, zastąpienie projektu i Restore recovery domykają najnowszy zapis. Ręczny Save nadal zapisuje wybrany plik wprost. Przy nagłym zakończeniu procesu ostatnie zmiany z okresu debounce mogą nie zdążyć trafić do pliku awaryjnego.
- Odczyt przebiegu audio korzysta z pojedynczego worker-a, anulowania starych żądań i cache ośmiu plików według ścieżki, daty modyfikacji i rozmiaru. Przebieg uwzględnia wszystkie kanały; spóźniony wynik nie zastępuje aktualnego utworu.
- Podgląd capture jest ograniczony do 960×540 i nominalnie 25 fps, z jedną przetwarzaną klatką. Nagrywanie otrzymuje oryginalny obraz oraz dźwięk. Praca nad podglądem AVFoundation odbywa się poza kolejką dostarczającą próbki nagrania; DeckLink kopiuje mały raster po przyjęciu klatki przez limiter.
- Walidacja usuwa duplikaty komunikatów słownikiem, zachowując dotychczasową kolejność wyniku. Usunięto kwadratowe wyszukiwanie przy wielu błędach.
- Undo/Redo zachowuje wybór istniejącego utworu, kamery i ujęcia; cofnięcie dodania utworu przywraca widoczny timeline.
- REC zamyka znany fragment przed skokiem zegara do LTC i rozpoczyna kolejny po skoku. Dotyczy pierwszego Follow, Resume po pytaniu o relock i rozbieżnego automatycznego powrotu. Ciągły relock zachowuje jedno ujęcie.

Pętla sterowania 5 ms, uprawnienia do wyjść i kolejka sprzętowa pozostają niezależne od rysowania interfejsu. Algorytm odświeżania aktywnych ujęć obsługuje także nakładające się bloki w błędnym projekcie. Długi AUX ma własny indeks, więc nie wymusza skanowania wygasłych ujęć Program.

## Pomiary

Pomiary CPU w zoptymalizowanym runnerze `swiftc -O`; bez urządzeń, GUI i zapisu na dysk. Fixture: 40 źródeł, 10 utworów, do 40 000 ujęć. Wyniki przedstawiają konkretne operacje i nie są pomiarem FPS całego okna.

| Operacja | Przed zmianą | Po zmianie |
| --- | ---: | ---: |
| Walidacja 10 000 unikalnych błędów | 3399 ms | około 12 ms |
| Odczyt aktywnych ujęć, projekt 40 000 bloków | 1,822 ms | około 0,00072 ms |
| Dane układu timeline, 20 utworów / 20 000 bloków | około 51 ms na ponowne filtrowanie | około 14,5 ms pierwszej budowy; 0,155 µs kolejnego odczytu |
| Kopia podglądu BGRA 4K | 33 177 600 bajtów | 2 073 600 bajtów |

Skalowanie syntetycznej klatki 4K do 960×540: mediana 8,23 ms, p95 około 9,0 ms. Rozmiar rastra zmniejszył się 16 razy. Natomiast samo kodowanie JSON dużego projektu nadal zajmuje około 190–200 ms; poprawa polega na pracy w tle i łączeniu kolejnych edycji w jeden zapis.

Budowa cache i pierwsza walidacja po dużej edycji nadal wykonują jednorazową pracę. W fixture 40 000 ujęć AppStore cache zajmował około 22 ms, walidacja około 18 ms. Przy typowym odtwarzaniu korzystamy z już przygotowanych wyników. Pełne rysowanie bardzo długiego timeline po dużej zmianie wymaga osobnych pomiarów w rzeczywistym projekcie.

Szczegóły metodologii i surowe wyniki: [metodologia](performance/2026-10-12/methodology.md), [baseline](performance/2026-10-12/baseline.txt), [aktualny benchmark](performance/2026-10-12/current.txt). Powtórzenie: `zsh Scripts/benchmark-performance.sh`.

## Weryfikacja

**267 aktualnych scenariuszy programowych przechodzi.**

| Zestaw | PASS |
| --- | ---: |
| Swift Testing — core i adaptery | 103 |
| Conductor — zegar, REC, kolejki i uprawnienia | 36 |
| AppStore — edycja, cache, Undo, UI delivery | 39 |
| Parser OSC | 12 |
| Pliki wideo / timecode / proxy | 5 |
| Nagrywanie MOV | 7 |
| Cache timeline | 15 |
| Przebiegi audio | 8 |
| Podgląd i niezależność nagrania | 7 |
| HTTP API / Companion | 35 |

`zsh Scripts/test.sh` zakończył się kodem 0 (224 przypadki przed ostatnią poprawką granic REC). Po tej poprawce ponownie wykonano `zsh Scripts/test-conductor.sh` (36 przypadków, w tym 8 nowych) i `zsh Scripts/test-api.sh` (35). W sumie powyższa tabela zawiera 267 scenariuszy; powtórzeń nie doliczamy. Pełny runner obejmuje też trzy nowe zestawy timeline/waveform/preview.

Nowe regresje odtworzone na starej logice REC wykryły sześć błędów: wydłużanie ujęcia przez nieznany skok w przód albo gubienie wcześniejszego fragmentu przy skoku wstecz. Poprawiona logika zachowuje osobne znane przedziały.

Zbudowano `build/KosaEdit.app`, wersja 0.4.1, build 5. Weryfikacja lokalnego podpisu `codesign --verify --deep --strict` poprawna. Cztery dołączone PDF-y zachowują zweryfikowaną dokumentację funkcji 0.4 w PL/EN i są identyczne z plikami źródłowymi w `output/pdf`. Lokalizacja ma 555 kluczy w obu językach, bez brakujących literalnych odwołań.

SHA256 pliku wykonywalnego: `f66cb0cdc83cc1861bb760194bfcc04c86623ae5da5fcb41b92a988fe1e11b3a`.

Logi: [testy programu](performance/2026-10-12/software-tests.log), [końcowy Conductor](performance/2026-10-12/conductor-tests.log), [końcowy API](performance/2026-10-12/api-tests.log), [build](performance/2026-10-12/build.log).

Test z zablokowanym podglądem przez produkcyjny receiver AVFoundation i recorder zapisał oraz odczytał wszystkie 25 klatek 1280×720 i 48 000 próbek audio. Podgląd miał 960×540. Testy receiverów dodatkowo zachowały 101/101 próbek wideo i 100/100 audio w AVFoundation oraz 51/51 wideo i 50/50 audio w DeckLink. Testy używają wygenerowanych próbek, bez uruchamiania kart.

Kopia PerfQA z osobnym identyfikatorem została uruchomiona na projekcie demo: sprawdzono pierwszy render wskaźnika, odtwarzanie zegara, przesunięcie widoku i widok realizatora z całą setlistą. Sesję testową zakończono. Otwarte projekty użytkownika pozostały w swoich dotychczasowych aplikacjach. Automatyzacja UI nie służyła do pomiaru FPS; opóźnienia obserwacji narzędzia ograniczają ocenę animacji. Przeciąganie i zmiany długości ujęć mają pokrycie testami logiki, bez nowego pełnego testu gestów na dużym projekcie.

Długie nagrywanie, obciążony projekt z LTC, czas cięć ATEM oraz zachowanie fizycznych urządzeń wymagają scenariuszy z [ACCEPTANCE.md](ACCEPTANCE.md). Native SDK nadal wykonuje swoją konwersję do BGRA. Nagrania MOV zachowują dotychczasowe funkcje wersji 0.4; optymalizacja nie dodaje ścieżki timecode do MOV.

## Dalszy audyt techniczny

Do objęcia osobnym testem pozostaje generacja callbacków dekodera LTC przy zmianie urządzenia lub restarcie wejścia: już zakolejkowany callback powinien zachować tożsamość poprzedniej sesji aż do odbioru przez Conductor. Ta optymalizacja nie zmienia protokołu callbacków LTCAudioReceiver. Przed próbą hot-plug/restart trzeba sprawdzić tę kolejność, także podczas REC.
