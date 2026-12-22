# KosaEdit 0.7.2 (11) — ARM, J/K/L i płynność / test report

2026-10-13. **1155 kontroli oprogramowania zaliczonych, 0 błędów**. Pełny `Scripts/test.sh` zakończył się kodem 0. Po ostatniej poprawce oczekiwania na poprzednie ujęcie przy przesunięciu timecodu ponownie uruchomiono cały zestaw rdzenia oraz Conductor. Liczby poniżej uwzględniają końcowe wyniki i nie doliczają powtórzeń. Dodatkowo: 43 kontrole HTTP, 16 modułu Companion i 1 IPC spakowanego modułu.

[test-summary.json](qa/2026-10-13-v0.7.2/test-summary.json) oraz logi zawierają wyniki poszczególnych kontroli.

| Zestaw | Zaliczone |
|---|---:|
| Swift Testing | 187 |
| Conductor | 85 |
| AppStore | 95 |
| Playback | 18 |
| Remote encoder | 12 |
| Remote parser | 19 |
| Media metadata | 10 |
| Capture recording | 7 |
| Timeline cache | 45 |
| Native timeline | 32 |
| Waveform | 8 |
| Capture preview | 9 |
| Workspace model | 95 |
| Panel layout | 145 |
| Workspace native host | 153 |
| Timeline keyboard | 74 |
| Camera prompt | 31 |
| User interface | 70 |

## ARM i kierunek odtwarzania

J, K i L działają przy ARM dla zegara wewnętrznego. J zachowuje ARM i przełącza zarządzane Program, Preview, dodatkowe M/E oraz AUX przez CUT przy zmianie aktywnego ujęcia. Nie wyzwala makr wstecz. Zmiana kierunku jednorazowo uzgadnia źródła przez CUT bez makra, a dalsze odtwarzanie do przodu używa ustawionych przejść i makr. K zakotwicza dokładną fazę zegara, uzgadnia przekroczoną granicę ujęcia i pozostawia ARM. Przy zerze reverse zatrzymuje zegar bez rozbrojenia.

Pauza operatora i DISARM pozostają aktywne do odpowiedniej komendy operatora. Resume at next cue działa osobno dla przejętych tras, także wstecz, w gap i przy przesunięciu timecodu przez granicę dnia. Cofanie używa zaplanowanej kamery; okna wyboru alternatywy dotyczą przebiegu do przodu. Niezarządzane wyjścia nie są zmieniane. Follow LTC, holdover i REC przełączeń zachowują własny zegar i blokują J/K/L; sam monitoring LTC pozwala sterować ręcznie. Stopnie 1x, 1,25x, 1,5x, 2x i reguły fokusu/autorepeat pozostają takie same.

## Zbadane moduły i optymalizacje

- **Zegar i silnik:** cache przedziału ujęcia w każdej trasie zamiast ponownego wyszukiwania przy każdej klatce; ciągły reverse nie uruchamia polityki seek co klatkę. Testy obejmują offset, kierunki, granice, makra, takeover i uprawnienia wyjść.
- **Timecode:** cache tekstu per widoczna klatka/FPS lub dziesiąta część sekundy; ukryte zegary nie formatują tekstu. Pomiar CPU: 90 000 callbacków wymaga 25 000 formatowań zamiast 90 000, czyli 72,2% mniej.
- **Timeline i CueView:** prefetch utrzymywany, dopóki mieści się w nim widok; etykiety kamer mają oddzielną rewizję. 3600 kroków natywnego podążania: 13 → 3 przebudowy rootu torów, 0 przebudów etykiet przy ruchu poziomym. CueView przeładowuje wyłącznie zmienione ACTIVE/kamery i zachowuje tabelę całej setlisty przy zmianie utworu.
- **Wideo:** synchronizacja z ułamkiem klatki, ograniczone sprawdzanie AVPlayer także na pauzie, najwyżej jeden seek w toku i jeden najnowszy oczekujący cel. Po potwierdzeniu pozycji przez działający zegar opóźniony seek używa świeżej fazy. Opuszczenie zakresu usuwa zaległy cel.
- **Sieć i Companion:** budowanie słowników, markerów i timecodów wraz z JSON odbywa się poza Main. Jedna migawka w toku i jedna najnowsza oczekująca; starsze nie są budowane. W teście z zablokowanym workerem 20 000 zgłoszeń uruchomiło tylko 2 builders. Interwał publikacji wykorzystuje czas monotoniczny.
- **LTC audio, capture, recording, waveform, metadata i adapter ATEM:** sprawdzono dotychczasowe ograniczenia kolejek, bramkowanie preview, render poza odbiorem, zachowanie oryginalnych próbek nagrania, anulowanie/cache oraz osobną kolejkę poleceń sprzętowych. Nie znaleziono podstaw do dodatkowej przebudowy tych ścieżek.

Pomiar rdzenia: 40 000 ujęć, 10 000 ticków i 8 tras — 792 wyszukiwania binarne i 79 200 trafień w cache zamiast 79 992 wyszukiwań. [ui-performance-summary.json](qa/2026-10-13-v0.7.2/ui-performance-summary.json) i [core-reverse-engine-final.log](qa/2026-10-13-v0.7.2/core-reverse-engine-final.log) zawierają szczegóły. Są to pomiary pracy CPU i przebudów, nie FPS ekranu ani opóźnienia rzeczywistego miksera.

## Pakiet i zakres weryfikacji

Kompilacja Release **0.7.2 (11)**, arm64 / macOS 14.0, i weryfikacja `codesign --verify --deep --strict` zakończone poprawnie. Zasoby w aplikacji odpowiadają wyjściowym PDF-om, modułowi Companion i obu językom (763 klucze). Sprawdzono 58 stron PDF, bez przekroczeń granic tekstu. SHA-256 programu: `3eb3e2acbfc935e23c1c032dc9c3174a3a719de05703543bd2fd1eb8801bf1d9`.

Zegar przy 25 tys. ujęć i zajętym Main: P95 spóźnienia ticka 2,358 ms, maksimum 2,460 ms. Wszystkie pięć formatów LTC odczytało po 300 kolejnych słów przy 96 kHz / 512 próbek. To wyniki jednego przebiegu na tym Macu.

Wynik kompilacji, podpisu, zasobów oraz SHA-256: [final-package.json](qa/2026-10-13-v0.7.2/final-package.json). Pomiary zegara i pięciu formatów syntetycznego LTC: [clock-performance.log](qa/2026-10-13-v0.7.2/clock-performance.log). Render i sprawdzenie czterech PDF: [pdf-qa-summary.json](qa/2026-10-13-v0.7.2/pdf-qa-summary.json).

Testy używają obojętnych adapterów, generowanych materiałów oraz prywatnych niewyświetlanych okien. Nie łączono się z fizycznym ATEM ani kartą audio, nie uruchamiano capture użytkownika i nie restartowano jego aplikacji. Płynność dekodowania wideo wstecz nadal zależy od kodeka; materiał bez natywnego reverse korzysta z ograniczonych seeków.

## English

**1155 software checks passed, zero failures.** The full test script passed; after the final reverse next-cue rollover correction, the complete core and Conductor suites passed again. Counts use the final results without double counting. HTTP API and packaged Companion integration passed.

Internal-clock J/K/L now preserves ARM. Reverse applies CUT on active-shot changes to permitted Program/Preview/M/E/AUX routes, without macros. A direction change aligns current sources once; forward then resumes normal transitions/macros. K aligns the exact pause position before freezing. Operator pause, DISARM and unmanaged outputs are preserved. LTC-follow/holdover and switch-recording still own their clocks.

Performance changes remove redundant clock formatting, host/label rebuilds and cue-cell reloads; cache route searches; move feedback construction off Main; and coalesce reference-player seeks while keeping fractional clock phase. Tests cover late localization updates and obsolete feedback/media requests. CPU benchmarks and invalidation counts are not screen-FPS or physical-hardware acceptance measurements. Release package hashes and PDF QA are recorded in the linked JSON files.
