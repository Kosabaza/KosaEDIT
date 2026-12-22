# KosaEdit 0.7.1 (10) - J/K/L / raport testów

2026-10-13. Zgodnie z wyborem użytkownika J i L mają limit 2x oraz stopnie 1x, 1,25x, 1,5x, 2x. K oznacza pauzę.

## Wynik

**1088 kontroli oprogramowania zaliczonych, 0 błędów**. Pełny `Scripts/test.sh` zakończył się kodem 0 i obejmuje 1028 kontroli; ponadto zaliczono 43 testy HTTP, 16 modułu Companion i 1 IPC finalnego pakietu. Powtórnych przebiegów tych samych przypadków nie doliczono. [test-summary.json](qa/2026-10-13-v0.7.1/test-summary.json) i logi dokumentują wyniki.

| Grupa | Zaliczone |
|---|---:|
| Swift Testing | 169 |
| Conductor | 79 |
| AppStore | 90 |
| Playback | 18 |
| Remote parser | 19 |
| Media metadata | 10 |
| Capture recording | 7 |
| Timeline cache | 42 |
| Native timeline | 28 |
| Waveform | 8 |
| Capture preview | 9 |
| Workspace model | 95 |
| Panel layout | 145 |
| Workspace native host | 153 |
| Timeline keyboard | 73 |
| Camera prompt | 31 |
| User interface | 52 |

## Zachowanie transportu

Kliknięcie ścieżki lub linijki w Camera lanes / Edit track nadaje fokus skrótom. Osobne naciśnięcia przyspieszają; systemowe powtarzanie przy przytrzymaniu nie zwiększa stopnia. Zmiana kierunku lub pierwsze odtwarzanie po K zaczyna przy 1x. Menu Show control udostępnia te same trzy akcje.

K zachowuje dokładną pozycję, ARM i bieżący stan wyjścia. J rozbraja automatykę przed cofaniem i unieważnia oczekujące komendy; nie odtwarza ponownie cięć ani makr. L po J pozostaje rozbrojone do jawnego ARM. L przy zwykłym odtwarzaniu do przodu zachowuje ARM. Cofanie zatrzymuje się przy 00:00:00:00. Follow LTC, holdover i REC przełączeń blokują J/K/L; sam odczyt LTC ich nie blokuje. Tekst, listy, dialogi i inne okna zachowują klawisze.

Zmiana tempa i kierunku zachowuje fazę ułamka klatki. Timecode i natywny playhead używają tej samej pozycji, czasu monotonicznego i podpisanej szybkości. Numer identyfikacyjny komendy zapobiega cofnięciu drabinki przez opóźnione potwierdzenie. Testy obejmują szybkie naciśnięcia, stare projekty i odpowiedzi, wszystkie formaty FPS, granice dnia, pauzę i ujemne chwilowe korekty.

Duży i mały podgląd nadal współdzielą jeden AVPlayer. Wstecz audio referencyjne jest wyciszone; powrót naprzód przywraca ustawienie operatora. Dla kodeka bez natywnego reverse odtwarzacz pauzuje i wykonuje ograniczony częstotliwością seek do pozycji zegara. Płynność tego wariantu zależy od kodeka i materiału; nie jest to gwarancja ciągłego dekodowania wstecz.

## Pakiet i pomiary

Release 0.7.1 (10) skompilował się dla arm64/macOS 14.0. `codesign --verify --deep --strict` zaliczony; cztery PDF-y i moduł Companion w aplikacji odpowiadają plikom wyjściowym. Oba języki mają 763 zgodnych kluczy. [final-package.json](qa/2026-10-13-v0.7.1/final-package.json) zawiera hashe i weryfikację zasobów.

SHA256 programu: `45d0606fd361b8f51aaa60d681f35c80f8c93a3bdf52e2eec3e1bed3c19dc101`.

Próba syntetyczna 25 tys. ujęć potwierdziła działanie zegara 5 ms przy zajętym Main: P95 spóźnienia 2,420 ms, maksimum 7,727 ms. Wszystkie pięć formatów LTC odczytało po 300 kolejnych słów przy 96 kHz / 512 próbek. To pomiar tego przebiegu na tym Macu, nie pomiar dokładności fizycznego miksera. Log: [clock-performance.log](qa/2026-10-13-v0.7.1/clock-performance.log).

Podręczniki PL/EN mają po 21 stron, instrukcje Companion po 8. Wszystkie 58 stron wyrenderowano w 120 dpi i sprawdzono wizualnie; 0 przekroczeń granic tekstu. Testy natywne używały niewyświetlanych okien i obojętnych adapterów. Fizyczny ATEM, generator LTC, karta audio i Stream Deck nie były używane. Aplikacja użytkownika nie była restartowana.

## English

**1088 software checks passed with zero failures.** J and L use the requested 1x, 1.25x, 1.5x, 2x steps in reverse/forward; K is a phase-preserving pause. Keyboard focus, autorepeat, delayed acknowledgements, LTC/REC guards and all clock formats are covered.

Reverse disarms and cancels queued switcher commands, suppressing cuts/macros. Forward after reverse requires explicit ARM; ordinary forward transport and K preserve ARM. Clock/playhead share signed fractional sampling. Reverse video is muted and uses bounded seeks when native reverse is unavailable. No physical hardware or codec-wide reverse performance acceptance is claimed.

The arm64/macOS 14 release and deep strict signature check passed. Bundled resources match their outputs, and all 58 PDF pages were rendered/inspected with zero text-bounds violations. JSON and individual logs contain final evidence.
