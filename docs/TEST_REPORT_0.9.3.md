# KosaEdit 0.9.3 (22) — testy i wydanie

14 października 2026 / 14 October 2026. Zakres: import utworów z sygnału audio LTC w WAV oraz osobne nagranie audio utworu, także przy reference video.

## Wynik

**1239 kontroli programowych zaliczonych, zero błędów i ostrzeżeń w końcowych przebiegach.** Core: 319 testów w 39 suite. AppStore: 240, w tym 15 nowych kontroli audio i 12 integracji importu. Workspace: 407, w tym 64 nowe kontrole nowych widoków PL/EN. Testy rzeczywistych WAV: 114. Nie doliczano historycznych wydań, diagnostycznych powtórek ani kontrolek z wcześniejszego przebiegu AppStore 228. Dokumenty i pakiet są weryfikowane oddzielnie.

| Zestaw | Zaliczono | Dowód |
| --- | ---: | --- |
| Core | 319 | [log](qa/2026-10-14-v0.9.3/core.log) |
| AppStore | 240 | [log](qa/2026-10-14-v0.9.3/appstore-wav-song.log) |
| Workspace host / native PL + EN | 407 | [log](qa/2026-10-14-v0.9.3/workspace-host.log) |
| Real WAV LTC scanner | 114 | [log](qa/2026-10-14-v0.9.3/wav-ltc-scanner.log) |
| Conductor | 96 | [log](qa/2026-10-14-v0.9.3/conductor.log) |
| Reference audio | 26 | [log](qa/2026-10-14-v0.9.3/reference-audio.log) |
| Media inspection | 10 | [log](qa/2026-10-14-v0.9.3/media.log) |
| Remote state encoder | 12 | [log](qa/2026-10-14-v0.9.3/remote-state-encoder.log) |
| Waveform | 15 | [log](qa/2026-10-14-v0.9.3/waveform.log) |

[Raport maszynowy](qa/2026-10-14-v0.9.3/regression-summary.json).

## Import audio LTC

Importer File / panel setlisty / Setlist manager obsługuje do 128 plików WAV naraz. Nie używa BWF/iXML zamiast LTC i nie otwiera urządzenia wejściowego ani AVPlayer. Skan działa strumieniowo poza głównym wątkiem, w blokach 16 384 próbek, ze stałym ograniczeniem pamięci, postępem i anulowaniem. Utwór przyjmuje nazwę pliku bez rozszerzenia; nazwa, TC początku i liczba klatek pozostają lokalnym szkicem aż do Import songs.

114 kontroli korzysta z rzeczywistych testowych WAV: pięć formatów projektu przy 44,1/48/96 kHz, PCM16/24/32, float32/64, WAVE_EXTENSIBLE i RF64, mono/stereo, automatyczny/jawny kanał. Sprawdzono pozycję pierwszej próbki LTC i początkowy fragment słowa, DF na granicy minuty, północ, błędny fps/DF, powtórzenia/przerwy/skoki, zbyt krótki lub urwany sygnał, ciszę na końcu, uszkodzenie i zmianę pliku w trakcie odczytu. Dwa stabilne kanały LTC, także identyczne, wymagają wyboru operatora. Godzinny sparse WAV o logicznym rozmiarze około 346 MB został anulowany po pierwszym bloku, bez odczytu całego pliku.

Pełna walidacja zestawu odrzuca kolizję z aktualnym projektem lub innym wierszem, zakres poza dobą TC, niepoprawną długość/nazwę oraz nieaktualny fps. Jeden błędny wiersz nie tworzy częściowej zmiany; operator może go jawnie usunąć. Poprawny batch tworzy jeden Undo/Redo. Bieżący wybór utworu, głowica, zegar i dekoder wideo pozostają takie same; pusty projekt wybiera pierwszy nowy utwór bez seeku do jego TC. Wszystkie nowe utwory mają puste ujęcia i nie mają audioPath ani videoPath.

ProjectIO.save/load sprawdza zapis pochodzenia LTC, oryginalnego fps/TC/próbek oraz niezależnego audio i wszystkich trzech wyborów odsłuchu. Starszy JSON bez nowych pól dekoduje nil. Po ręcznej zmianie fps projektu pierwotny fps źródła nadal jest poprawnym zapisem historii. Niepoprawne parametry pochodzenia są odrzucane przez walidację. Schemat 1 pozostaje bez zmian.

## Osobne audio i ciągłość

Song audio recording jest dostępne w managerze setlisty i Reference media. Faktyczny PCM WAV przechodzi inspekcję AVFoundation i dochodzi do readyToPlay; podczas testu pozostaje wyciszony/zatrzymany. Przypisanie, zastąpienie, usunięcie i Undo/Redo zachowują nazwę/TC/długość utworu i wideo In/Out. Plik zaczyna się od aktualnego początku utworu i kończy na granicy utworu lub pliku; nie ma osobnego audio In/Out.

Automatic preferuje przypisane audio, a jawny wybór pozwala słuchać nagrania utworu lub wideo. Przy wideo działa osobny odtwarzacz audio; przy samym audio dotychczasowy odtwarzacz nie jest dublowany. Audio obu źródeł nie sumuje się. Wstecz, niedostępne wyjście i szybkie tempo bez obsługi kodeka wyciszają odsłuch. Brak przypisanego pliku daje status relinku bez cichego przejścia na dźwięk wideo. Ta sama ścieżka, która jest LTC tego utworu, jest odrzucana jako nagranie muzyczne.

Symulacja rzeczywistej klasy odtwarzania obejmuje **180 sekund** ciągłego audio z zaburzeniami/buforowaniem co **5 sekund**: **0 seeków i 1 zapis wybranego tempa**. Sam dryft nie powoduje korekt prędkości ani okresowego restartu. Testy sprawdzają wspólne JKL do 8×, hamowanie przeciwnym klawiszem, K przy oczekującym seeku, zmianę źródła, nowy projekt, reverse, brak wyjścia, stan paused readiness, błędy dekodera oraz ponowny relink tej samej ścieżki bez zbędnego Undo. Podczas audytu poprawiono seek cofający pozycję po zakończeniu ręcznego przewinięcia na pauzie oraz status błędu dekodera przy zatrzymanym zegarze.

## Natywny interfejs i ochrona

407 kontroli workspace używa prawdziwych NSHostingView/NSControl w niewidocznych prywatnych oknach. Nowy importer renderuje sześć pól dwóch wierszy, poprawne szkice, nazwy/TC/liczbę klatek i przewijalny kontener. Nowe nagranie audio ma czytelne nazwy, relink/status, przyciski i wybór źródła w obu językach. Obserwatory projektu/fps/REC/otwierania oraz zniknięcia widoku anulują skan; zatwierdzenie starego kontekstu nie zmienia danych. Sprawdzono draft-only edycję, poprawną atomową akceptację i całkowite Undo. [Rzeczywiste obrazy PL/EN](qa/2026-10-14-v0.9.3/ui).

W diagnostycznym renderowaniu dwie kontrole pełnej równości projektu wymagały ustabilizowania opóźnionego zapisu języka do konfiguracji testowej. Fixture jawnie domyka ten zapis przed snapshotem; końcowy przebieg nie osłabia porównania projektu ani ochrony przed odsłuchem LTC. Skrócono polską etykietę Auto-detect, aby cały wybór pozostawał czytelny.

Blokady ARM/REC/hasła, trwające otwieranie/zapis i UUID/fps są sprawdzane przed skanem oraz przed atomowym zapisem. Edycja źródeł/import nie uruchamia automatyki ani urządzeń. Przegląd drugiego agenta potwierdził ochronę przed nieaktualnymi callbackami, poprawne anulowanie i brak pozostałych konkretnych błędów. Poprawiono także wybór istniejącego utworu przy ponownym otwarciu managera po Undo importu.

## Dokumenty i pakiet

Sześć aktualnych PDF PL/EN ma **158 stron**: Manual53/53, Companion16/16, Changelog10/10. Wszystkie strony wyrenderowano i sprawdzono; **128 kontroli dokumentów**, zero błędów. Nowe instrukcje pokazują pełny import i odsłuch na dwóch diagramach; historia i sekcja skrótów pozostają kompletne. Root niezależnie sprawdził strony nowych procedur i dzienników zmian. [QA i hashe](qa/2026-10-14-v0.9.3/documentation-qa.json), [przegląd](qa/2026-10-14-v0.9.3/documentation-review.md).

Pakiet **0.9.3 (22)** przeszedł `codesign --verify --deep --strict`; architektura **arm64**, minimum **macOS14**. SHA-256 podpisanej binarki: `7b36affb1d85d230465635caff0d6de32d70f70bf0d408544ab80e28089abf2a`. Wszystkie sekcje kodu/danych odpowiadają kompilacji release. Po **1130** kluczy PL/EN jest zgodnych w JSON, strings i pakiecie. Sześć pakietowych PDF odpowiada finalnym PDF i manifestowi dokumentów. Ikona oraz ICNS pozostają identyczne z zaakceptowanym wydaniem. **308 zamrożonych plików źródłowych** oraz źródła/PDF dokumentacji pozostały zgodne po pakowaniu. [Kontrola pakietu](qa/2026-10-14-v0.9.3/package-content.json), [build](qa/2026-10-14-v0.9.3/package-build-final.log).

Testy korzystały z adapterów bez połączenia ze sprzętem, prywatnych preferencji i niewidocznych okien; nie aktywowano okien ani schowka użytkownika. Bieżącej aplikacji i niezapisanego projektu użytkownika nie zmieniano ani nie restartowano. Nie wykonano fizycznego odbioru LTC, ATEM/capture, sesji Companion ani odsłuchu na SSL2+/MacBooku. Sprawdzono rzeczywisty PCM WAV, przygotowanie dekodera i deterministyczną ciągłość; nie jest to pomiar słyszalnych przerw konkretnego urządzenia. Przed ręcznym uruchomieniem nowego build/KosaEdit.app zapisz aktualną pracę.

## English

**1239 software checks passed, zero final failures/warnings**: Core319/39 suites, AppStore240, native workspace407, real WAV scanner114, Conductor96, reference audio26, media10, remote encoder12 and waveform15. Historical totals, diagnostic repeats and PDF/package checks are excluded.

LTC-only WAV files create songs in one atomic Undo batch with editable filename-derived names, start TC and frame duration. Scanning is bounded, cancellable and off Main; real-file coverage includes formats/sample rates, sample anchors, channel ambiguity, fps/drop-frame boundaries, discontinuities, corrupt/changing files and long-file cancellation. Sources are provenance, never listening attachments. Legacy schema1 migration and actual save/load retain original LTC metadata and listening selection.

Separate song recordings coexist with reference video using an exclusive listening source and shared output/mute/volume/JKL. Real PCM AVPlayer readiness was verified muted/paused. A 180-second transport simulation with 5-second jitter/buffering produced zero periodic seeks and one speed write. Tests include paused readiness, K/source changes, stale results, missing files, decoder failure and same-path relink. No audible physical acceptance was claimed.

Six PDFs provide 158 rendered/inspected pages and 128 passing document checks. The arm64/macOS14+ package passes strict signing, code-section/resource integrity and source/document freeze verification. The user's running project was not changed or restarted. Save current work before manually opening the new application; physical mixer/LTC/SSL2+/MacBook listening remains a separate acceptance step.
