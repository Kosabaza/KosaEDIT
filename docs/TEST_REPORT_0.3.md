# KosaEdit 0.3.0 — raport testów

Data: 12 października 2026. Apple Silicon, lokalny macOS i Apple Command Line Tools.

## Wynik

**190 sprawdzeń zakończonych powodzeniem**: 159 testów z `Scripts/test.sh` i 31 sprawdzeń działającego HTTP/API Companion. Po końcowych zmianach wyglądu wykonano ponownie kompilację pakietu; nie zmieniały one logiki poleceń.

| Zestaw | Wynik | Co sprawdza |
| --- | --- | --- |
| Swift Testing, 16 zestawów | 91 / 91 | Timecode, silnik, trasy, edycja, pozioma projekcja setlisty, MXF/QuickTime metadane, walidacja HTTP, capture bez urządzenia |
| Produkcyjny Conductor z atrapami adapterów | 22 / 22 | Kolejkowanie sterowania, nagrywanie, generacje połączeń, monitoring LTC bez przesuwania zegara, timeout i szybkie Start → Stop LTC |
| Produkcyjny AppStore z SwiftUI/Combine | 29 / 29 | Undo, usuwanie kamer, markery, surowy LTC, AVPlayer, wybór tras zdalnych, dostępność wejścia, odrzucanie operacji podczas REC |
| Rzeczywisty parser OSC | 12 / 12 | Token, typy argumentów, indeksy, padding, obcięte i nadmiarowe dane |
| Rzeczywisty AVFoundation/konwerter FFmpeg | 5 / 5 | MOV H.264, ścieżka tmcd, Source In, format i konwersja ProRes z zachowaniem źródła i TC |
| Działający HTTP/API Companion na kopii QA | 31 / 31 | Autoryzacja, błędy, capabilities, PGM/PVW/AUX, setlista, markery, ARM, jawny REC start/stop, odpowiedzi konfliktów |

Testy API wykonano wyłącznie na osobnym projekcie demo z Rehearsal outputs, HTTP 18088 i OSC 19000. Skrypt chroni przed użyciem z rzeczywistymi wyjściami. Nie uruchamia odbioru LTC ani nie łączy miksera. Token nie jest zapisywany w raporcie. Polecenie 202 oznacza walidację i przekazanie do wykonania, nie potwierdzenie fizycznego cięcia.

## Sony FX6 i rzeczywisty MXF

Plik użytkownika: `testowy plik Sony FX6`. Oryginał pozostał bez zmian.

- Sony MXF, H.264 High 4:2:2, 10 bit, 1920 × 1080, 50 fps.
- Długość: 2637,72 s (43 min 57,72 s).
- Pierwszy timecode: **01:09:07:00**, NDF. Czytnik MXF KLV i ffprobe zwróciły zgodny wynik.
- AVFoundation nie odtwarza bezpośrednio tego pliku na sprawdzanym Macu.
- FFmpeg dołączony do aplikacji utworzył trzysekundowy ProRes do próby. AVFoundation odtwarza ten plik, odczyt timecode pozostaje 01:09:07:00, a wyciszony AVPlayer poprawnie przewinął do 2,0 s.
- Jawne zastosowanie timecode do projektu 25 fps daje 103675 klatek; Source In 2 s daje 103725. Niezgodne rodziny czasu, np. 29.97 NDF → 25 lub DF → NDF, wymagają ręcznej pozycji.

Nie wykonywano konwersji całych 43 minut pliku użytkownika. Funkcja aplikacji przetwarza cały wskazany plik; dłuższe proxy wymaga czasu i wolnego miejsca. Można również podpiąć gotowe proxy, które zaczyna się wraz z oryginałem i obejmuje wybrany Source In/Out. Narzędzia FFmpeg i ffprobe, licencja, oficjalne źródła oraz skrypt budowy są dołączone do pakietu. Oba narzędzia mają minimalny system macOS 14.0, zgodny z aplikacją.

## Próba interfejsu

W oddzielnej kopii `KosaEdit-QA03.app` sprawdzono:

1. Zwijanie i rozwijanie panelu setlisty: nagłówek pozostaje dostępny, sąsiedni panel otrzymuje miejsce.
2. Focus timeline: znikają panele i transport; Restore workspace przywraca układ. Skrót ⌘⇧F oraz menu pozwalają powrócić również z widoku Cue list.
3. Edytor markerów: wybór CHORUS, zmiana nazwy oraz TC 01:01:00:00 → 01:01:01:00, widoczna aktualizacja w tabeli i na timeline.
4. Okno operatora: powiększony TC, duże trasy M/E, bieżący i następny marker oraz lista ujęć; układ obejrzano na ekranie.
5. Start serwera i status Running dopiero przy gotowych HTTP oraz OSC. Widoczny adres i oba porty.
6. Capture: widok wyboru backendów i komunikat braku urządzeń na używanym Macu. Fizycznego urządzenia wideo w tej próbie nie wykryto.
7. W czasie własnej próby użytkownika widoczny był dekodowany LTC z SSL 2+ Mk II w trybie monitor only (np. 01:02:13:04), przy osobnym zatrzymanym zegarze aplikacji (01:00:05:19). Potwierdza to wyświetlanie przychodzącego LTC bez włączonego podążania.

Poziome mapowanie utworów i zachowanie właściwego TC mają osobne testy dla powtarzanych, malejących i nieciągłych timecode’ów. Natywne przewijanie pracuje z odświeżaniem 60 Hz; interpolacja i wygładzanie dotyczą obrazu timeline. Nie zmieniają chwil wysyłania komend. Widok realizatora ma własny zakres, układ, zoom i wysokości torów. Pełnoekranowy widok i dłuższa płynność pozostają częścią próby operatorskiej.

## Dokumentacja i pakiet

Podręczniki PL i EN: po 12 stron. Przewodniki Companion PL i EN: po 5 stron. Wszystkie 34 strony wyrenderowano i obejrzano; poprawiono przelew ostatniego rozdziału. Dokumenty są dołączone do menu Documentation. Słowniki EN/PL mają zgodne zestawy kluczy, bez brakujących literalnych etykiet interfejsu.

Kopia odzyskiwania sesji QA jest zachowana w `docs/qa-sessions/`. Bieżąca sesja użytkownika pozostaje otwarta. Przed następną próbą należy zapisać swój projekt i uruchomić gotowy pakiet `build/KosaEdit.app`, który zawiera końcowe zmiany.

## Próba z mikserem

Nie potwierdzono fizycznego przełączania ATEM, dokładności jednej klatki, długiego koncertu, capture z USB/UVC/UltraStudio ani działania Companion na docelowym komputerze i sieci LAN. Kolejny etap to `docs/ACCEPTANCE.md`: Program/LTC należy nagrać wspólnie, sprawdzić opóźnienie, ręczne przejęcie, zanik i powrót sygnału, reconnect oraz zachowanie po minimalizacji i w trybie pełnoekranowym.
