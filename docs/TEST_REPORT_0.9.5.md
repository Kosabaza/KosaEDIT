# KosaEdit 0.9.5 (24) — testy i wydanie

14 października 2026 / 14 October 2026. Poprzednia wersja: 0.9.4 (23).

## Wynik oprogramowania

**2242 kontrole programowe zaliczone, zero błędów i ostrzeżeń w końcowych przebiegach.** Zliczono tylko kanoniczne zestawy poniżej. Fokusowane 13 audio Core, 10 placement Core, 12 native timeline, 9 context AppStore, 2 archive oraz 82 drag-native są częścią odpowiednich pełnych zestawów i nie zostały doliczone drugi raz. Nie doliczono testów PDF, pakietu ani wcześniejszych wydań. Pełne Core 359 uzupełnił końcowy fokus dwóch metod archiwum po dodaniu jawnego ograniczenia zakresu liczbowego; liczba unikalnych metod pozostaje 359.

| Zestaw | Zaliczono | Dowód |
| --- | ---: | --- |
| Core — 46 suites | 359 | [log](qa/2026-10-14-v0.9.5/core.log) |
| AppStore | 299 | [log](qa/2026-10-14-v0.9.5/appstore.log) |
| Conductor | 111 | [log](qa/2026-10-14-v0.9.5/conductor.log) |
| Native workspace PL/EN | 859 | [log](qa/2026-10-14-v0.9.5/workspace-host.log) |
| Native timeline/edytory/operator/preview | 384 | [log](qa/2026-10-14-v0.9.5/user-interface.log) |
| Rzeczywiste WAV LTC | 114 | [log](qa/2026-10-14-v0.9.5/wav-ltc-scanner.log) |
| Remote encoder | 12 | [log](qa/2026-10-14-v0.9.5/remote-state-encoder.log) |
| Waveformy setlisty | 13 | [log](qa/2026-10-14-v0.9.5/song-timeline/setlist-waveforms.log) |
| Konfiguracja operatora/reżysera | 20 | [log](qa/2026-10-14-v0.9.5/song-timeline/monitor-configuration.log) |
| Widok tabletu | 23 | [log](qa/2026-10-14-v0.9.5/song-timeline/operator-network.log) |
| Capture A/V | 19 | [log](qa/2026-10-14-v0.9.5/capture-recording.log) |
| Project configuration DTO | 29 | [log](qa/2026-10-14-v0.9.5/project-configuration.log) |

[Raport maszynowy](qa/2026-10-14-v0.9.5/regression-summary.json).

## Nagrywanie oraz rzeczywiste współrzędne audio

Surowy odebrany LTC zapisuje rzeczywiste próbki wybranego kanału do PCM24 WAV; nie jest syntetyzowany ani odtwarzany. Niezależny zapis audio używa wybranego wejścia i mono/pary stereo, natywnej częstotliwości karty, metadanych BWF/iXML oraz dziennika zmian zegara. BWF opisuje pierwszą próbkę; JSON zachowuje zdarzenia z ich współrzędnymi w fizycznym pliku. Zapis długich plików przechodzi RIFF→RF64, nie nadpisuje istniejących plików i zachowuje poprawny prefiks przy błędzie/zmianie formatu/nieciągłości. Pusty zapis nie twierdzi, że powstał WAV. Bufor zapisu ograniczono do 8 MiB; nadmiar nie powoduje cichego wyrzucania próbek.

Testy rzeczywistych plików sprawdzają PCM24 mono/stereo, BWF timeReference low/high, fps/DF, dokładność pierwszej próbki, RF64 oraz ponowne dekodowanie nagranego LTC. Wejście AUHAL wybiera wskazaną kartę bez zmiany systemowego domyślnego wejścia i częstotliwości. Przegląd niezależny potwierdził routing i lifecycle; zgłoszenie potencjalnego overflow zostało zweryfikowane względem aktualnego walidatora, a archiwum ma dodatkowy jawny zakres przed konwersją do Int64. [Audyt](qa/2026-10-14-v0.9.5/audio-recording-audit.json). Podstawy formatu/routingu: [EBU BWF](https://tech.ebu.ch/docs/tech/tech3285.pdf), [Apple TN2091](https://developer.apple.com/library/archive/technotes/tn2091/_index.html).

## Automatyczne dopasowanie do timeline

Zgodnie z odpowiedzią użytkownika zaimplementowano zarówno metadane TC, jak i automatyczne umieszczanie ukończonego audio. Pierwsza próbka i późniejsze zdarzenia wyznaczają poprawne odcinki 1× w przód. ReferenceAudioClip przechowuje absolutny początek oraz Source In/Out. Jeden WAV może pokrywać wiele utworów z różnymi offsetami; częściowa pierwsza klatka jest przycinana do siatki, a fizyczny plik pozostaje kompletny. Pusta setlista tworzy utwory z nazwy pliku, z podziałem przy północy. W istniejącej setliście przypisuje się przecięcia utworów; zakresy poza nią, kilka odcinków na jeden utwór, pauzy, reverse/inne prędkości oraz nieznane współrzędne otrzymują raport. Istniejące osobne audio pozostaje zachowane; „Replace audio in selected song” wymaga jawnego działania. Automatyka nie rozciąga czasowo nagrania.

Całe przypisanie jest jednym Undo. Przygotowanie przebiega poza MainActor; instalacja sprawdza sesję dokumentu, fps, rewizję i równość projektu, aby nie nadpisać równoległego zapisu przełączeń. Blokada edycji, cue REC i zajęte I/O odkładają przypisanie do kolejki FIFO. Kolejka i ostatnie nagranie zapisują się z projektem, odtwarzają z nowym kontekstem i wznawiają po odblokowaniu. Zamknięcie domyka WAV i przypisanie przed Save; projekt z hasłem zachowuje oczekujące współrzędne bez obchodzenia blokady. New/Open wymagają zakończenia nagrywania/przypisania. Edytor pozycji audio ma guard starego projektu/klipu/fps także przy identycznych UUID.

Cztery przypadki odtwarzania kontrolują przesunięty początek, dokładny Out, wspólny dekoder na granicy utworów oraz brak okresowych seeków. Pierwsza integracja ujawniła regresję 13 wcześniejszych przypadków ciągłego audio; zachowano dotychczasowe mapowanie niejawnych/dekodujących się mediów, przy pozostawieniu ścisłych granic jawnego klipu. Wszystkie te przypadki teraz przechodzą.

## Projekty, timeline i panele

Nowy projekt: 10 kamer, zero utworów, virtual switcher. Poprawiono początkową pozycję 0 i reset zaznaczenia. Cue REC bez utworu jest odrzucane lokalnie i przez API, aby nie zgubić przełączeń; niezależne audio może utworzyć utwór po zakończeniu nagrania.

A→B oraz ponowne otwarcie tego samego UUID otrzymują nową sesję dokumentu, wymuszają nowy host timeline i odrzucają wcześniejsze clock/record/permission callbacks. Sprawdzono także faktyczny obraz Alpha→Beta→Gamma, równe ID i geometrię oraz serializację mediów/offsetów/ustawień. Ukryte okno testowe symuluje widoczność tylko dla optymalizowanego koordynatora; osobno potwierdzono, że rzeczywiste okno nigdy nie zostało pokazane. Produkcyjna optymalizacja dla zasłoniętych okien pozostała aktywna.

Szeregowy cache waveformów ma budżet około 4 MiB i uwzględnia wszystkie utwory oraz In/Out. Rzeczywisty PCM i raster potwierdzają pusty prefiks/tail oraz odpowiednią amplitudę wybranego i niewybranego utworu. Opisy i osiem kolorów zapisują się z projektem; opis jest konfigurowalny w operator/director/tablet. Dwuklik setlisty podczas ręcznego odtwarzania zachowuje prędkość/kierunek JKL. LTC LOCK, cue REC oraz busy blokują ręczny skok. Brak reference video nie tworzy komunikatu na timeline.

Natywne gesty paneli wykorzystują tytuł/uchwyt, nie przechwytują przycisków, poprawnie wstawiają przed/za sąsiadem w dockach i grupach okien. Stary lub anulowany drag nie zmienia nowego kontekstu. Zwijanie ma obszar 30×28 punktów. Workspace 859 obejmuje rzeczywiste kontrolki, scroll i 24 warianty Switcher status oraz recording panel 240×220/680×520 w EN/PL.

## Zakres potwierdzenia

Nie otwierano fizycznego ATEM, kart Scarlett/SSL, wejść audio, capture, urządzeń PTZ ani połączeń realizacji. Nie aktywowano ani nie restartowano aplikacji użytkownika z niezapisanym projektem, nie zmieniano jego schowka ani domyślnych urządzeń macOS. Testy używają prywatnych preferencji, bezczynnych adapterów i niepokazywanych okien.

Follow LTC ponownie używa poprawnego monitora i świeżego TC zamiast restartować kartę; łagodne powiadomienia USB są sprawdzane względem rzeczywistego formatu. Jedno kliknięcie i błędne routingi są pokryte testami adaptera, lecz Scarlett Solo/2i2 4th Gen oraz odsłuch SSL/Mac wymagają próby na sprzęcie. [Plan odbioru](ACCEPTANCE.md).

## Dokumentacja i pakiet

Końcowy pakiet `build/KosaEdit.app` ma wersję **0.9.5 (24)**, architekturę **arm64** i minimum **macOS 14.0**. Release build zakończył się bez błędów i ostrzeżeń. Weryfikacja podpisu `codesign --verify --deep --strict` potwierdziła poprawny pakiet; wszystkie sekcje kodu i danych Mach-O odpowiadają binarium z końcowego builda. SHA-256 podpisanego pliku wykonywalnego: `f0173768c97cb48defaf6ebaef8e854c17ae5c89d69cf8fc55b7dbc8df84a3e7`.

Sprawdzono niezmienność **341 zamrożonych plików źródłowych/konfiguracyjnych** oraz osobnego manifestu dokumentacji. Każda lokalizacja zawiera **1223 klucze**; źródłowe JSON, zasoby pakietu i `Localizable.strings` są zgodne. Ikona 3D odpowiada zatwierdzonemu obrazowi.

Sześć końcowych PDF-ów obejmuje **186 stron**: instrukcje PL/EN po 61, Companion PL/EN po 17 i dzienniki zmian PL/EN po 15. **272 kontrole dokumentacji zaliczone**, bez błędów; wszystkie strony zostały wyrenderowane i obejrzane. PDF-y dostarczone w aplikacji mają identyczne hashe jak pliki w `output/pdf`.

[Weryfikacja pakietu i komplet hashy](qa/2026-10-14-v0.9.5/package-content.json), [log pakowania](qa/2026-10-14-v0.9.5/package-build.log), [kontrola dokumentacji](qa/2026-10-14-v0.9.5/documentation-qa.json), [przegląd wizualny i treści](qa/2026-10-14-v0.9.5/documentation-review.md).

Pakiet został przygotowany bez uruchamiania ani restartowania aplikacji użytkownika. Po zapisaniu bieżącego projektu należy zamknąć aplikację i uruchomić nowy pakiet ręcznie. Fizyczny Scarlett 4th Gen, ATEM, odsłuch oraz długie nagrania pozostają punktami odbioru sprzętowego.
