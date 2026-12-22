# KosaEdit
Podręcznik użytkownika i dokumentacja obsługi
PL | 0.12.1 (38) | 2026-10-20

Podręcznik opisuje KosaEdit 0.12.1: obsługę, ćwiczenia skrótów, konfigurację projektu i odbiór produkcyjny. Angielskie nazwy identyfikują interfejs EN, a polskie objaśnienia dotyczą tych samych działań. Zrzuty pokazują prywatne projekty testowe i nie potwierdzają połączenia z fizycznym mikserem.

[page]
[toc]

## 1. Pierwsze uruchomienie
### Wymagania i szybki start
Apple Silicon oraz macOS 14 lub nowszy. Sterowanie sprzętowe korzysta z zainstalowanego ATEM Switchers. Podgląd UltraStudio wymaga Desktop Video. Biblioteki producenta nie są dołączane do aplikacji.

1. Otwórz `build/KosaEdit.app`. Nowy projekt ma **10 kamer, brak utworów i włączone Rehearsal outputs**, czyli mikser wirtualny. Kolejne uruchomienia mogą wczytać ostatni zapisany projekt; zegar i automatyka pozostają zatrzymane. Ustawienia startu opisuje rozdział 2.
2. W **Setlist manager** wybierz **Add song** albo **Import songs from LTC WAV…** i przygotuj ujęcia. Wybierz utwór, naciśnij **ARM**, potem **Play**. Obserwuj Program oraz nadchodzące ujęcia.
3. Wybierz Camera lanes, Edit track albo Cue list. Kliknij ujęcie, zmień opis i trasę w Inspector. Zapisz własną kopię przez Save As.
4. Przed podłączeniem sprzętu sprawdź fps, zakresy timecode, mapowanie wejść i zasady ręcznego przejęcia.

### Pierwsza próba w dziesięć minut
1. Otwórz KosaEdit. Podczas przygotowania realizacji pozostaw włączone **Rehearsal outputs / Wyjścia próbne**.
2. Dodaj utwór w **Setlist manager**, wybierz go i widok **Camera lanes / Tory kamer**. Naciśnij **Fit timeline / Dopasuj timeline** i kliknij tor, aby nadać mu fokus klawiatury.
3. **Cmd+N** dodaje ujęcie. Wybierz kamerę i wyjście, wpisz instrukcje i zapisz. Dwuklik bloku otwiera mały edytor przy ujęciu; przeciągnięcie dowolnej krawędzi zmienia długość.
4. **L** rozpoczyna odtwarzanie, **K** zatrzymuje je w bieżącej pozycji, a **J** pozwala przejrzeć materiał wstecz. Strzałki przechodzą o klatkę lub do granicy cięcia. Transport nie uzbraja miksera.
5. W **Output control / Sterowanie wyjściami** wybierz M/E oraz AUX zarządzane przez program i uzbrój automatykę przyciskiem **ARM**. Porównuj aktywne ujęcia z kafelkami rzeczywistych wyjść.
6. W **Ustawienia > Widoki operatora i realizatora** wybierz zakres instrukcji i kolejność sekcji. Zapisz projekt przez **Cmd+S**.

### Pięć różnych informacji
| Wskazanie | Znaczenie |
| --- | --- |
| Zaznaczone ujęcie | Element aktualnie edytowany w Inspectorze. Zwykłe zaznaczenie timeline nie przesuwa zegara; nawigacja Queue / Sequential może podążać za ujęciem. |
| Aktywne ujęcie | Zaplanowany blok obejmujący bieżącą klatkę programu. Różne wyjścia mogą mieć aktywne ujęcia jednocześnie. |
| Rzeczywiste wyjście | Źródło odczytane z miksera lub wirtualnej magistrali. Plan timeline nie potwierdza fizycznego przełączenia. |
| ARM | Zgoda na wykonywanie automatyki. Odtwarzanie i odbiór LTC nie uzbrajają jej samodzielnie. |
| LTC LOCK | Włączenie prowadzenia zegara. ON obejmuje też oczekiwanie lub holdover; odbiór sygnału potwierdź w LTC input. |

[note:Zalecana kolejność nauki|Przygotuj projekt i kamery, przećwicz skróty z rozdziału 7, następnie skonfiguruj LTC, uprawnienia wyjść i ekrany operatorów. Przed realizacją wykonaj odbiór na fizycznym zestawie.]


[image:docs/assets/v0.9.0/main-timeline.png|Główny układ edycji z interfejsem EN. Rozmiary i położenie paneli można dostosować.]

## 2. Projekty, zapis i wymiana danych
### Projekt i odzyskiwanie
`.kosaedit` to JSON schematu 1 zapisany atomowo. Zawiera źródła wraz z opcjonalnymi domyślnymi tytułami nagrywanych ujęć, utwory, ujęcia, markery, polityki, linki i zakresy mediów oraz ustawienia aplikacji opisane w tym podręczniku. Może zawierać metadane TC pliku i link do proxy. Nie pakuje plików wideo/audio ani firmware miksera. Stare projekty bez ustawień aplikacji i z samym videoPath są nadal odczytywane; domyślnie video zaczyna się przy początku utworu.

**Save / Cmd+S** zapisuje aktualny plik razem z najnowszymi ustawieniami: także ostatnim wpisanym znakiem tokenu i ostatnim rozmiarem okna. Save As tworzy wskazaną kopię. Zmiany konfiguracji oznaczają projekt jako niezapisany i trafiają do odzyskiwania. Tymczasowe odzyskiwanie nie zastępuje własnego zapisu. Przy zamykaniu lub otwieraniu innego projektu aplikacja proponuje zapis, odrzucenie albo anulowanie.

Pasek projektu pokazuje **nazwę pliku**, liczbę utworów, kamer i ujęć oraz **Opening project / Project loaded / Saving project / Project saved**. Przycisk informacji otwiera **Project file details** ze ścieżką, podsumowaniem i **Show project in Finder**. Tytuł głównego okna zawiera nazwę realizacji i pliku. Dzięki temu można potwierdzić, który projekt faktycznie został wczytany.

Odczyt i zwykły zapis pliku odbywają się w tle; **Cancel** przerywa oczekiwanie na otwarcie i zachowuje bieżący projekt. Przy zmianie projektu lub wyjściu aplikacja czeka na zaakceptowany zapis przed zakończeniem. Błędny lub nieaktualny wynik odczytu nie zastępuje danych. **Project loaded** oznacza wczytanie projektu i ustawień; osobno mogą trwać **Loading reference media** i przygotowanie proxy. Sprawdź szczegóły zamiast utożsamiać brak gotowego wideo z niewczytanym projektem. Nowsze zmiany powstałe podczas zapisu zachowują **Unsaved changes** i wymagają kolejnego Save.

### Potwierdzenie zmiany projektu
Po **Project loaded** timeline jest budowany dla nowego dokumentu, również gdy dwa pliki mają to samo ID projektu lub podobne zakresy utworów. Bloki, etykiety i oczekujące odcinki zapisu poprzedniego projektu nie przechodzą do nowego. Sprawdź nazwę pliku i liczniki, potem wybierz utwór lub Whole setlist. Pusty nowy projekt celowo pokazuje tory kamer bez zawartości utworów.

Przed New/Open zakończ **nagrywanie audio/LTC i oczekujące dopasowanie**; aplikacja blokuje zmianę dokumentu, gdy są aktywne. Zmiana anuluje stare waveformy. Przed Quit zakończ REC przełączeń. Zwykłe wyjście rozbraja/zatrzymuje zegar, domyka WAV i dozwolone przypisanie przed pytaniem Save. Blokada hasłem zachowuje oczekujące współrzędne z projektem bez edycji timeline.

### Status autozapisu i wersje odzyskiwania
W **Preferences > Project > Recovery and version history** sprawdź **Last successful autosave / Ostatni poprawny autozapis** oraz ewentualny błąd. Zapis odzyskiwania jest opóźniany po serii zmian i wykonywany w tle. Nieudana próba pozostaje do ponowienia; Cmd+S nadal świadomie zapisuje zaakceptowaną realizację.

Każdy UUID projektu ma własną trwałą historię do **30 wersji**. Podczas dalszej edycji kopie powstają nie częściej niż co **30 sekund**; oczekujący zapis przy zamykaniu/zmianie dokumentu także może zachować wersję. To ograniczona historia zmian, nie rejestr każdego naciśnięcia klawisza.

Kliknij **Refresh history**, wybierz datę i sprawdź podgląd nazwy oraz liczby utworów/ujęć. **Restore selected version as unsaved changes** przywraca zawartość jednym krokiem Undo, zachowując bieżący plik docelowy, konfigurację połączeń i ochronę edycji. Wymaga zgody na edycję oraz zatrzymanego REC przełączeń. Sprawdź timeline, następnie zapisz albo użyj Save As. **Show history in Finder** pokazuje kopie; zawierają tokeny i ścieżki projektu, ale nie kopiują samych mediów.

### Otwieranie, start i odzyskiwanie w tle
**Open**, **Open recent**, ponowne otwieranie przy starcie i **Recover last edit** korzystają ze wspólnego odczytu projektu w tle. Duży JSON jest dekodowany poza wątkiem interfejsu. Pasek aktywności pokazuje otwieranie albo **Reading recovery…**; **Cancel** na pasku aktywności anuluje też odczyt przy starcie i odzyskiwanie. Wynik anulowanego, błędnego lub zastąpionego odczytu nie podmieni bieżącego dokumentu. Poczekaj na **Project loaded**, sprawdź nazwę i zawartość, następnie kontynuuj edycję.

Start nadal respektuje **Reopen last project at startup** i **Restore song and playhead position**. Poprawny odczyt przywraca zapamiętane zaznaczenie/pozycję z zatrzymanym i rozbrojonym transportem. Odczyt nie łączy sprzętu, nie uruchamia REC ani Follow LTC. Błąd zachowuje bieżący projekt. Wersje odzyskiwania pozostają ograniczoną historią, obok świadomego Save / Save As.

### CSV i EDL
CSV KosaEdit zachowuje źródła, trasy, czas, opisy, notatki, Enabled i indeks makra. Import zastępuje ujęcia wybranego utworu. Media i markery pozostają danymi projektu. Sprawdź fps oraz input ID przy przenoszeniu między stanowiskami.

CSV zachowuje także `alternative_source_id`, `alternative_input_id`, `alternative_source_name` i `camera_choice_lead_seconds`. Starsze CSV bez tych kolumn są odczytywane bez alternatywy i z domyślnym wyprzedzeniem 5 sekund. Przy przenoszeniu sprawdź mapowanie wejścia kamery głównej oraz alternatywnej.

EDL CMX3600 obsługuje ograniczony podzbiór: Program M/E 1, CUT i MIX, bez makr i kamer alternatywnych. Eksport odrzuca włączone ujęcia z alternatywą zamiast usuwać wybór; użyj CSV albo pliku projektu. Pozostałe trasy i przejścia również są jawnie odrzucane. Pliki Premiere/Resolve sprawdź na kopii.

### Co zachowuje Save
Zapis `.kosaedit` obejmuje konfigurację potrzebną do powrotu do tej samej realizacji, a także listy nazw ujęć i ich przypisania kamer. Zmieniaj ustawienia w zwykłych panelach i wybierz **Save / Cmd+S**. Save odczytuje ich bieżące wartości bez oczekiwania na zakończenie opóźnionego zapisu odzyskiwania.

| Grupa | Zapisywane wartości |
| --- | --- |
| Mikser i sterowanie sieciowe | IP miksera, tryb próby, tokeny podglądu/Companion i lista dostępów operatorów, opcjonalny dawny token, porty HTTP/OSC; zgody wyjść i zasady automatyki pozostają danymi projektu. |
| LTC i capture | Trwały identyfikator oraz nazwa wejścia LTC, kanał; identyfikatory urządzeń capture i audio, SDI/HDMI i format capture. |
| Dźwięk referencyjny | Link nagrania i wybór odsłuchu każdego utworu; wyciszenie, głośność i wybrane wyjście audio. |
| Timeline i widoki | Układ i zoom, zakres setlisty, magnes, siatka i snap, Follow, powiększenie timeline, ustawienia Director i Operator oraz filtry Cue list. |
| Preferencje i okna | Język, wygląd Cue list/wideo, bieżący układ paneli, osobne okna i geometria głównego okna. |
| Pozycja pracy | Wybrany utwór, kamera i pozycja głowicy. |

Lista ostatnich plików i kolekcja nazwanych układów pozostają lokalne. Pliki mediów i proxy są linkami, więc muszą być dostępne także na drugim stanowisku. Eksport User preferences albo Workspace przenosi wybrany zakres ustawień; pełny projekt zachowuje całą powyższą konfigurację.

Projekt zachowuje także ścieżki własnych **FFmpeg i ffprobe**. Aplikacja uruchamia tylko narzędzia wcześniej wybrane i zaufane na tym Macu. Ścieżki z innego stanowiska pozostają wskazówkami w projekcie; do ponownego **Choose FFmpeg** używane są narzędzia dołączone lub domyślne.

**Audio file recording** zachowuje dodatkowo tożsamość/nazwę osobnego wejścia audio, pierwszy kanał, Mono/Stereo, opcję automatycznego dopasowania i ostatni folder nagrań. Oczekujące współrzędne oraz źródło ostatniego ukończonego nagrania zapisują się także z projektem; media pozostają oddzielnie. Pliki mediów pozostają na dysku. Otwarcie przywraca wybory przy zatrzymanym zapisie; niedostępna zapisana karta nie jest zastępowana przypadkowym interfejsem.

### Powrót do realizacji
Otwarcie projektu przywraca ustawienia i pozycję pracy, ale **nie uruchamia** automatyki, odtwarzania, serwera, capture ani MIDI. Zegar jest zatrzymany i rozbrojony przy 1x, Follow LTC pozostaje wyłączone. Sam monitor LTC może wrócić, jeśli wybrane urządzenie jest dostępne i aplikacja ma zgodę na mikrofon. Przed Play/ARM sprawdź stan połączenia i wejścia.

Urządzenia są dopasowywane po trwałym identyfikatorze. Jeśli zapisana karta jest niedostępna, aplikacja informuje o tym i oczekuje świadomego wyboru; nie przełącza wejścia LTC na przypadkową kartę. Okna są dopasowane do dostępnych ekranów. Nowy projekt otrzymuje świeży token: zaktualizuj Companion i linki operatorów. Projekt starszej wersji nadal się otwiera; nowe ustawienia są opcjonalne, a schemat pliku pozostaje 1.

### Ostatni projekt i pozycja pracy
W **Workspace > User preferences** opcja **Reopen last project at startup** otwiera ostatni zapisany `.kosaedit`. **Restore song and playhead position** przywraca też wybrany utwór i wskaźnik. Wyłącz przywracanie pozycji, aby zaczynać od pierwszego utworu, albo ponowne otwieranie, aby startować z pustym projektem z 10 kamerami. Projekt pozostaje zatrzymany, rozbrojony i przy 1x; usługi podlegają opisanym wyżej zasadom odtwarzania ustawień.

**File > Open recent** pokazuje do 12 projektów. Clear recent projects usuwa historię, zachowując pliki. Zakładka macOS może odnaleźć przeniesiony plik, jeśli system potrafi go rozwiązać. Niedostępny plik wybierz przez Open. Niezapisane zmiany są dostępne przez **Recover last edit**; otwarcie zapisanego pliku nie zastępuje Save ani odzyskiwania.


## 3. Układ, panele i okna
### Dostosowanie głównego okna
Otwórz **Workspace > Customize workspace**. Setlist, Cameras, Inspector, Switcher status, LTC input, Network server, Capture / recording, Event log oraz Reference media są niezależnymi panelami. Każdy może znajdować się po lewej, po prawej, u góry, na dole, w osobnym oknie albo być ukryty. Oś czasu pozostaje centralną częścią pracy. Menu nagłówka pozwala zmienić położenie, kolejność i widoczność. Przeciągnij uchwyt nagłówka na inny panel, do obszaru dokowania albo na cel **Float panel**. Osobne okna opisano w tym rozdziale.

Przeciągaj uchwyty przy obszarach paneli, aby zmienić ich szerokość lub wysokość. Uchwyty między panelami zmieniają preferowany rozmiar pojedynczego panelu. W ustawieniach są także pola liczbowe, przyciski krokowe i suwaki: po bokach ustawiasz szerokość obszaru, u góry i na dole — wysokość. Preferowany rozmiar panelu oznacza jego wysokość w bocznym obszarze albo szerokość u góry i na dole. Strzałki w ustawieniach zmieniają kolejność paneli w danym obszarze.

**Fit panels to available space** powiększa lub zmniejsza rozwinięte panele, aby wypełnić ich obszar. Wyłącz tę opcję, aby zachować preferowane rozmiary i przewijać obszar paneli. Małe główne okno tymczasowo ogranicza rozmiary obszarów, aby pozostawić miejsce na timeline; powiększenie okna przywraca preferowane rozmiary. Gdy zawartość nie mieści się w panelu, można ją przewijać, więc zmniejszenie panelu nie usuwa kontrolek. Długie formularze i tekst zawijają się albo przewijają w obrębie panelu.

**Lock resize handles** chroni przed przypadkową zmianą rozmiaru i przeciąganiem paneli myszką w głównym oknie. Ustawienia liczbowe, menu położenia i zwijanie pozostają dostępne. Show live cues oraz Show status bar osobno sterują dodatkowymi paskami głównego okna. Zmiany układu są zapisywane z projektem, ale nie przesuwają timecode ani nie zmieniają wyjść miksera.

**Editing preset**, **Live preset** oraz **Compact preset** włączają gotowe układy. Aby zachować własny, wpisz nazwę i wybierz **Save current layout**. Zapis obejmuje położenie, kolejność i preferowane rozmiary paneli, stan zwinięcia, rozmiary obszarów oraz opcje wyświetlania. Wybierz zapisany układ i kliknij Apply, aby go przywrócić. Zapis pod istniejącą nazwą aktualizuje dany układ; ustawienia informują o tym przed zapisem. Kosz wymaga potwierdzenia i usuwa zapis bez zmiany bieżącego układu. **Reset layout** przywraca ustawienia domyślne i zachowuje zapisane układy. Kolekcja nazwanych układów pozostaje na tym Macu; bieżący układ jest również częścią zapisanego projektu.

### Niskie panele LTC i serwera sieciowego
**LTC input** i **Network server** dobierają układ do rzeczywistej szerokości panelu. Przy szerokości od 430 pkt albo w niskim panelu od 320 pkt szerokości i do 180 pkt wysokości status jest po lewej, a kompaktowe przyciski i ustawienia po prawej. To układ wygodny w Bottom/Top lub szerokim osobnym oknie: kontrolki są obok, a nie pod timecodem lub statusem. Wąski albo wysoki panel boczny zachowuje układ pionowy i własne przewijanie. Nie trzeba zmieniać presetu po przeniesieniu panelu.

W LTC przyjmowany kod, status i poziom sygnału pozostają blisko siebie; po prawej są karta, kanał, Monitor/Follow i zwijana sekcja Audio file recording. Network pokazuje status oraz HTTP/OSC obok startu/stopu. W najciaśniejszym poziomym LTC ikona łącza steruje Follow, a przebieg fali monitorem; zielony stan oznacza ich włączenie. W ciasnym Network start/stop mają symbole odtwarzania/zatrzymania; kopiowanie linku i otwarcie strony również mają ikony. Koło zębate, moduł Companion i kompaktowe kontrolki mają pełne podpowiedzi oraz nazwy dla VoiceOver. Jeśli rozwinięto nagrywanie audio albo długi status wymaga miejsca, przewiń zawartość lub zwiększ wysokość docka.

### Zwijanie paneli i pełny timeline
Większy minus w nagłówku zwija panel do tytułu; strzałka rozwija go ponownie. Oba przyciski mają obszar trafienia 30 × 28 pkt, również w kompaktowych nagłówkach. Zwinięty panel zachowuje preferowany rozmiar do ponownego rozwinięcia. Stan zwinięcia jest zapamiętywany lokalnie, w nazwanych układach i w projekcie. Expand all panels w ustawieniach układu rozwija wszystkie panele.

**Focus timeline** lub **Cmd+Shift+F** ukrywa panele i pozostałe sekcje głównego okna, pozostawiając timeline. Restore workspace lub ten sam skrót przywraca układ. Przycisk Full screen timeline dodatkowo włącza pełny ekran macOS. Wyjście z pełnego ekranu i przywrócenie paneli są osobnymi czynnościami; żadna z nich nie zatrzymuje realizacji.

### Minimalizowanie
Użyj **Workspace > Minimize**, skrótu **Cmd+M** lub standardowego przycisku okna macOS. Minimalizacja nie zatrzymuje zegara ani automatyki. Aby wstrzymać realizację, użyj odpowiednio Stop lub Disarm.

Główny nagłówek ma też większe przyciski **Minimalizuj** i **Maksymalizuj / przywróć okno**. Drugi przełącza między dostępnym obszarem pulpitu a poprzednim rozmiarem; działa też **Cmd+Option+Return**. To osobna funkcja od pełnego ekranu macOS i Focus timeline. Przycisk kłódki blokuje/odblokowuje edycję projektu opisaną w rozdziale 16.

### Gdy panel jest zbyt mały
Nagłówek pozostaje widoczny, a zawartość ma własny zakres przewijania. Przewijaj wewnątrz panelu, aby dotrzeć do kontrolek poniżej widocznego obszaru. Aby zapewnić więcej miejsca, zwiększ preferowaną wysokość lub szerokość panelu albo powiększ jego obszar. Jeśli preferowane wymiary mają pozostać dokładne, wyłącz Fit panels to available space; obszar paneli będzie można przewijać zamiast zmniejszać panele. Rozwinięty panel ma minimalną wysokość 90 pkt po bokach albo minimalną szerokość 180 pkt u góry i na dole. Na małym ekranie zacznij od Compact preset i pozostaw rzadziej używane panele zwinięte lub ukryte.

| Sytuacja | Działanie |
| --- | --- |
| Dolne kontrolki formularza są poza panelem | Przewiń zawartość panelu, rozwiń go albo zwiększ preferowany rozmiar. |
| W obszarze jest więcej paneli, niż mieści się na ekranie | Przewiń obszar, zwiń panel albo przenieś go w inne miejsce. |
| Rozmiar liczbowy różni się od widocznego | Sprawdź Fit panels to available space oraz miejsce dostępne w głównym oknie. Preferowane wymiary wracają, gdy jest dość miejsca. |
| Nie można przeciągnąć uchwytu lub nagłówka | Wyłącz Lock resize handles lub Lock workspace. Ustawienia i menu paneli działają także przy blokadzie. |
| Panel został ukryty | Użyj Workspace > Show panels albo zmień Hidden na obszar paneli w Customize workspace. |

Przed wypróbowaniem innego układu zapisz bieżący pod opisową nazwą. Zastosowanie zapisanego układu jest natychmiastowe; nie wczytuje ponownie projektu realizacji ani nie przerywa odtwarzania. Reset layout przywraca domyślne położenie i wymiary, zachowując zapisane układy.

### Dokładne odkładanie paneli
Chwyć **uchwyt lub tytuł nagłówka**; przyciski, menu i pola zachowują własne działania. Upuszczenie w pierwszej albo drugiej połowie panelu wstawia przed nim albo za nim. W poziomej grupie okna i w zakładkach kolejność wynika z lewej/prawej połowy. Puste doki pozostają celami, a zajęte panele otrzymują upuszczenie bezpośrednio. Puszczenie poza celem anuluje ruch. Zmiana projektu lub przywrócenie układu anuluje poprzednie przeciąganie; opóźnione zdarzenie nie przestawi nowego układu.

### Kilka paneli w jednym oknie
W **Workspace > Customize workspace > Window groups** wpisz New window group name, zaznacz panele i wybierz **Create window group**. Wybrane panele trafiają do jednego osobnego okna. Menu nagłówka panelu **Join window group** pozwala dołączyć do istniejącej grupy albo utworzyć New window group.

| Group layout | Układ zawartości |
| --- | --- |
| Tabs | Jeden panel widoczny; przełączasz go zakładkami. |
| Vertical split | Panele jeden nad drugim; uchwyty zmieniają wysokości. |
| Horizontal split | Panele obok siebie; uchwyty zmieniają szerokości. |

Przeciągnij uchwyt innego panelu na nagłówek grupy, aby go dodać. Upuszczenie przy zakładce ustawia kolejność. Menu okna zawiera **Add panel**, zmianę układu, **Separate all panels**, **Dock group panels** i **Hide window group**. Separate panel from group wydziela pojedynczy panel. Zamknięcie grupy ją ukrywa; przywróć ją przez Show window group w ustawieniach albo Window groups w menu Workspace. Nie zatrzymuje to zegara.

Zmień nazwę grupy i zatwierdź Enterem. Jej skład, kolejność, układ, rozmiary i pozycja są zapisywane z projektem, nazwanym układem oraz eksportem Workspace. Po zmianie monitora okno trafia na dostępny ekran. Lock workspace chroni uchwyty przed przypadkowym przeciąganiem; jawne zmiany w menu pozostają dostępne.

### Ustawienia od razu we właściwej sekcji
Przycisk **koła zębatego** w nagłówku panelu otwiera jego sekcję Settings, również w osobnym oknie lub grupie. Switcher status kieruje do Switcher, LTC input do LTC input, Network server do Network control, a Capture / recording do Capture. Cameras, Inspector, Reference media i Event log mają własne sekcje; Setlist otwiera Project. W Settings przełączaj sekcje w bocznej liście. Samo otwarcie sekcji nie zmienia ustawień projektu ani wyjść miksera.

### Przenoszenie paneli i dopasowanie stanowiska
Przeciągaj **uchwyt w nagłówku panelu**, nie kontrolki wewnątrz niego. Podczas ruchu pojawiają się cele dokowania i **Float panel**. Upuszczenie na inny panel zmienia kolejność; cel obszaru przenosi panel do tego obszaru. Float panel tworzy osobne, skalowalne okno. Tę samą czynność wykonasz przez menu nagłówka.

Osobne okno przesuwasz za pasek tytułu, a rozmiar zmieniasz za krawędzie macOS. Wewnętrzny uchwyt pozwala zadokować je z powrotem. **Dock panel** przywraca domyślne miejsce danego panelu; możesz też jawnie wybrać Left, Right, Top lub Bottom. Minus zwija zawartość, zachowując rozmiar do ponownego rozwinięcia. Zamknięcie okna ukrywa panel; Workspace > Show panels przywraca go.

W Customize workspace wybierz **Compact panel headers** lub **Comfortable panel headers** i szerokość zwiniętych paneli poziomych. Wymiary, położenie i zwinięcie osobnych okien są pamiętane na Macu, w projekcie i nazwanych układach. Okna paneli chowają się przy minimalizacji głównego okna albo Focus timeline; powrót przywraca ich stan bez zatrzymywania zegara.

**Export workspace** przenosi bieżący układ w osobnym, wersjonowanym JSON. Import workspace stosuje go i oznacza konfigurację projektu jako zmienioną; nie zmienia ujęć ani uprawnień miksera. Eksport zachowuje rozmiary okien, a resetuje ich współrzędne ekranu; na drugim Macu panele otwierają się w dostępnej części ekranu. Pozycje zapisane z projektem są także dopasowywane po odłączeniu monitora. Własne układy nazwane zapisuj niezależnie przez Save current layout.

## 4. Kamery i ujęcia alternatywne
### Źródła i usuwanie kamery
Panel Cameras zawiera identyfikator kamery, nazwę, operatora i przycisk ręcznego CUT na Program M/E 1. Numer kamery w projekcie jest etykietą; jej input ID określa rzeczywiste wejście miksera. Opisz także grafikę, playback i inne źródła.

Kliknij prawym przyciskiem kamerę i wybierz **Delete camera** albo użyj przycisku usuwania w Inspector kamery. Aplikacja sprawdza przypisania główne i alternatywne we wszystkich utworach, także wyłączonych ujęciach. Jeśli kamera jest użyta, pokazuje liczbę ujęć, utwory i trasy. Wybierz zastępczą kamerę albo usuń kamerę razem z jej ujęciami. Usunięcie usuwa jej ujęcia główne i czyści alternatywy; ujęcia innych kamer planowanych pozostają. Zamiana aktualizuje obie role i usuwa alternatywę, która stałaby się identyczna z kamerą główną. Cancel zachowuje projekt. Undo przywraca całą operację. Usunięcie etykiety nie usuwa fizycznego wejścia ATEM-a. Przed usuwaniem kamery zatrzymaj REC, aby domknąć bieżące ujęcie.

### Szybka zmiana nazwy kamery
Kliknij nazwę dwukrotnie albo ołówek w panelu **Cameras** lub Inspector kamery. **Enter** zatwierdza nazwę, **Escape** anuluje. Kliknięcie poza polem zatwierdza poprawny wpis. Menu **Rename camera...** jest dostępne przy kamerze i jej etykiecie na timeline; pole w oknie potwierdź przyciskiem Rename. Puste nazwy są odrzucane, a spacje na początku i końcu usuwane.

Zmiana nazwy zachowuje ID kamery, wejście miksera, ujęcia i alternatywy. Całe zatwierdzenie ma jeden Undo; Undo i Redo nazwy działają także przy **ARM**, bez ponownej konfiguracji wyjść. Blokada edycji tras i czasów nadal obowiązuje. Usunięcie kamery lub wczytanie innego projektu podczas edycji nie przenosi wpisanej nazwy na inną kamerę.

### Domyślna nazwa ujęcia podczas REC
Każda kamera ma własną **Domyślną nazwę ujęcia / Default shot name** dla zapisu przełączeń miksera. Ustaw ją w **Ustawienia > Kamery / Preferences > Cameras** albo w panelu **Output control / Sterowanie wyjściami**, po rozwinięciu **Recorded shot names / Nazwy nagrywanych ujęć**. W kompaktowym panelu **Cameras / Kamery** włącz **Default shot names / Domyślne nazwy ujęć**, aby pokazać te pola bez otwierania ustawień. Wpisz nazwę ręcznie lub wybierz ją z list globalnych i list przypisanych do tej kamery. Przykład: kamera na bębny może mieć nazwę kamery **CAM 4 - Drums**, a domyślny tytuł nagrywanego ujęcia **Perkusja - plan bliski**.

**Enter lub Save / Zapisz** zatwierdza cały wpis, a **Escape** odrzuca szkic. Wpisywanie nie publikuje kolejnych liter do bieżącego nagrania. Puste pole przywraca używanie aktualnej nazwy kamery po zatwierdzeniu. Ten sam szkic przygotujesz, wybierając **Use camera name / Użyj nazwy kamery** w menu list i zatwierdzając. Późniejsza zmiana nazwy kamery zmieni też tytuły nowych nagrywanych bloków. Własny tytuł jest niezależny od nazwy kamery, również przy imporcie nazw z Companion. Zapis usuwa skrajne spacje; tytuł jest jednoliniowy i ma limit **4096 bajtów UTF-8**.

Domyślna nazwa jest zapisana przy kamerze w projekcie `.kosaedit`; użyj **Cmd+S**, aby ją zachować. Starsze projekty bez tego pola korzystają z nazwy kamery. Zmiana tworzy jeden Undo i może być zatwierdzona także podczas ARM lub REC, jeśli projekt jest odblokowany. Nie zmienia mapowania wejścia, tras, zegara ani odtwarzacza. Ponownie otwórz szkic, jeśli zmieniono domyślny tytuł w innym oknie, usunięto kamerę albo wczytano inny projekt.

[image:docs/assets/v0.9.2/camera-default-shot-titles-pl.png|Natywny panel nazw REC: pierwsza kamera ma własny tytuł, druga korzysta z nazwy kamery. Nazwa REC pod polem pokazuje zatwierdzony wynik; lista obok pola udostępnia gotowe nazwy.|280]

REC kopiuje tytuł do nowego bloku przy zamknięciu obserwowanego odcinka, także do ostatniego odcinka domykanego przy Stop REC. Dotyczy wszystkich wybranych tras **Program, Preview i AUX**. Zatwierdzona w trakcie REC nazwa może więc objąć jeszcze otwarty odcinek; już utworzone bloki zachowują wcześniejsze tytuły. Po zmianie listy gotowych nazw własny tytuł kamery pozostaje kopią tekstu. CSV i EDL przenoszą gotowe tytuły ujęć, ale nie ten domyślny tytuł kamery. Nie ustawia on nazwy pliku MOV w module Capture.

### Wybór alternatywnej kamery przed przejściem
Dla Program alternatywę ustawisz również w małym edytorze po dwukliku: **Alternative camera** i **Ask before transition · seconds**, domyślnie **5 s**. Zapisz cały szkic przez Enter/Save shot; bez odpowiedzi operatora przejście używa zaplanowanej kamery. Preview i AUX nie pokazują tych pól.

Dla ujęcia **Program** wybierz **Alternative camera** w Inspector. Alternatywa musi być zmapowana i różna od kamery planowanej. **Ask before transition · seconds** określa wyprzedzenie pytania: domyślnie **5 sekund**, zakres od 0 do 120. None wyłącza pytanie. Ujęcia Preview i AUX nie mają tej opcji.

Przy uzbrojonej automatyce przed początkiem ujęcia pojawia się pływające, niemodalne okno **Choose camera before transition**. Pokazuje docelowe M/E, przejście, zaplanowany timecode i odliczanie. Wybierz **Planned camera** albo **Alternative camera**. Przy kilku oczekujących wyjściach każde ma osobny wybór; **Keep all planned cameras** zatwierdza wszystkie kamery planowane.

Wybór przygotowuje zaplanowane ujęcie; nie wykonuje natychmiastowego CUT ani nie zmienia ujęcia zapisanego w projekcie. Początek, długość, przejście i makro pozostają takie same. Brak odpowiedzi albo zamknięcie okna zachowuje kamerę planowaną. Zegar działa podczas wyświetlania pytania. Zmiana utworu, seek, rozbrojenie i nowy przebieg timeline unieważniają oczekujące decyzje. Wynik fizyczny potwierdź w Switcher status.

## 5. Projektowe katalogi nazw i opisów ujęć
### Przygotowanie katalogu
Otwórz **Timeline > Manage shot name lists…**, **Preferences > Project** albo ikonę managera obok **Shot title**. Listy należą do bieżącego projektu. Jedna kamera może korzystać z kilku list, np. osobno kadrowanie i instrukcje do koncertu.

Wybierz **Add list**, wpisz **List name** i wklej nazwy w **Shot names · one per line**, po jednej w wierszu. Strzałki zmieniają kolejność list w menu; kolejność wierszy ustawia kolejność nazw. Delete list usuwa wpis w szkicu. **Save lists** zatwierdza całość jednym krokiem Undo; **Cancel** odrzuca szkic.

### Przypisanie kamer
**Available for all cameras** udostępnia listę wszystkim kamerom, również dodanym później. Wyłącz tę opcję i zaznacz jedną lub wiele kamer. Lista bez przypisań pozostaje zapisana, lecz jest ukryta w menu nazw kamer. Usunięcie kamery usuwa jej przypisania list; nie przenosi ich na kamerę zastępczą i nie zamienia listy w globalną.

Przy zapisie odstępy są normalizowane, puste wiersze i identyczne powtórzenia pomijane. Wielkość liter i kolejność pierwszego wystąpienia pozostają zachowane. Limity: **128 list w projekcie**, **512 nazw w liście**, **80 znaków nazwy listy** i **256 znaków tytułu katalogowego**.

### Wybór lub ręczna nazwa
W Add/Edit shot i Inspector wpisz **Shot title** albo wybierz tytuł z menu list. Zmiana kamery ujęcia odświeża pasujące listy. Cue list ma **Assign title** i **Edit title…** z edytowalnym polem rozwijanym; zatwierdź Save/Enter albo anuluj Cancel/Escape.

Wybór kopiuje tekst do ujęcia. Późniejsza zmiana lub usunięcie listy nie zmienia gotowych tytułów. Zmiany nazw i Undo/Redo zachowują zegar oraz wyjścia i nie wczytują ponownie wideo. Ręczne wpisywanie działa także bez katalogu. Edycja tytułów i list podlega zwykłej blokadzie przy ARM: rozbrój automatykę lub włącz live editing w Settings. Jeśli inne okno zmieni ujęcie, tytuł lub kamerę albo wczytasz inny projekt, ponownie otwórz nieaktualny edytor.

**Cmd+S** zachowuje katalog w pełnym `.kosaedit`. Starszy projekt bez list otwiera pusty katalog. CSV i EDL przenoszą tytuły ujęć, bez katalogu gotowych nazw.

[page]

### Listy gotowych opisów ujęć
**Timeline > Manage shot description lists… / Zarządzaj listami opisów ujęć…** otwiera projektową bibliotekę wskazówek dla operatorów. Manager jest też w **Preferences > Project**, **Preferences > Cameras** oraz przy polu opisu ujęcia. Działa obok istniejących katalogów nazw.

[image:docs/assets/v0.9.8/description-lists-pl.png|Manager list opisów: oddzielne wpisy zachowują akapity i przypisania kamer. Prywatny natywny widok testowy; Zapisz listy zatwierdza lokalny szkic.|380]

1. Wybierz **Add list / Dodaj listę** i wpisz **List name / Nazwę listy**, np. **Zbliżenia wokalu**.
2. Każdą instrukcję dodaj przez **Add description / Dodaj opis**. Zaznacz wpis i wpisz lub wklej pełny tekst poniżej. **Podziały wierszy należą do jednego opisu**; nie tworzą kolejnych wpisów. Przykład: „Utrzymaj półzbliżenie”, a w następnym akapicie „Przygotuj rozszerzenie na refren”.
3. Strzałki zmieniają kolejność list i opisów w menu. **Duplicate list / Duplikuj listę** tworzy kolejną edytowalną listę. Delete list oraz kosz przy wpisie usuwają elementy szkicu.
4. Włącz **Available for all cameras / Dostępna dla wszystkich kamer**, także dodanych później, albo zaznacz jedną lub wiele kamer. Kamera może korzystać z kilku list. Lista bez przypisań pozostaje zapisana i jest ukryta w menu opisów kamer.
5. **Save lists / Zapisz listy** zatwierdza cały szkic jednym krokiem Undo; następnie **Cmd+S** zachowuje projekt. **Cancel / Anuluj** odrzuca wszystkie zmiany managera.

[page]

### Przypisanie i zachowanie opisu
W **Add/Edit shot**, oknie **Quick edit shot** otwieranym dwuklikiem i **Inspector** rozwiń menu obok **Shot notes / opisu** i wybierz wpis. Zmiana kamery odświeża dostępne listy. Skrócone etykiety menu ułatwiają przeglądanie; wybór kopiuje **cały tekst z akapitami**. Możesz go dalej zmieniać ręcznie. W edytorze ujęcia zatwierdź cały szkic przez Save shot; Escape/Cancel go odrzuca.

W **Cue list** kliknij ujęcie prawym przyciskiem: **Assign description / Przypisz opis** przypisuje gotowy tekst, a **Edit description… / Edytuj opis…** otwiera ręczny szkic z wyborem listy. Podczas edycji opisu bezpośrednio w komórce menu prawego przycisku zawiera **Choose description / Wybierz opis**. Używaj zwykłego zatwierdzania i anulowania danego edytora.

Wybrany tekst staje się notatkami ujęcia. Późniejsza zmiana lub usunięcie listy zachowuje przypisane wcześniej opisy. Operatorzy, feedback Companion i eksporty korzystają z tych zwykłych notatek. CSV zachowuje opisy wieloliniowe w cudzysłowach; CSV/EDL nie przenoszą biblioteki. Starszy projekt bez biblioteki otwiera się bez list opisów.

Przy zapisie puste wpisy i identyczne opisy są usuwane; akapity i wewnętrzne odstępy pozostają. Limity: **128 list**, **512 opisów w liście**, **80 znaków nazwy listy** i **4096 znaków / 65 536 bajtów UTF-8 na opis**. Obowiązują ochrona projektu i zasady edycji przy ARM. Jeżeli inne okno zmieni listy, ujęcie lub sesję dokumentu, ponownie otwórz nieaktualny edytor przed zapisem.

## 6. Edycja timeline i ujęć
### Równoległe trasy
To samo źródło może być jednocześnie na Program, Preview i AUX. Każde użycie jest osobnym ujęciem z własną trasą i zakresem. W widoku kamer podwiersze pokazują kamerę razem z trasą. Edit track grupuje ujęcia według wyjścia. Nakładanie na różnych trasach jest dozwolone; na tej samej trasie bloki muszą być rozłączne.

W Inspector ustaw kamerę, początek, liczbę klatek, tytuł, notatki, Enabled, trasę i indeks M/E/AUX. Program obsługuje dostępne na mikserze przejścia. Preview i AUX wykonują CUT. Wzór WIPE, konfigurację DVE oraz media STINGER przygotuj na ATEM-ie. Opcjonalne makro uruchamia się przy początku ujęcia; wejście w środek nie powtarza tego efektu.

### Przeciąganie i magnes
Przeciągaj środek bloku, aby przesunąć ujęcie, albo lewą/prawą krawędź, aby zmieniać początek/koniec. Podgląd pokazuje wynik jeszcze przed puszczeniem myszki; operacja jest zatwierdzana jako jedna zmiana do Undo. Czas jest zaokrąglany do pełnych klatek.

Magnes przyciąga początek lub koniec przesuwanego bloku do krawędzi sąsiada lub wskaźnika w odległości 8 pikseli. Przy zmianie długości przyciąga edytowaną krawędź. Próg odpowiada różnej liczbie klatek zależnie od zoomu. Zabezpieczenie przed konfliktem ogranicza przesunięcie lub resize do wolnego zakresu na tej samej trasie, niezależnie od kamery. Snap to beat dodatkowo korzysta z BPM utworu. Po edycji sprawdź widoczne granice oraz Project check.

Kliknięcie lub przeciąganie linijki przesuwa głowicę odtwarzania. Przytrzymaj znacznik przy lewej lub prawej krawędzi widocznej osi, aby timeline przewijał się automatycznie; ruch trwa także bez kolejnych ruchów myszy. Po odejściu od krawędzi albo puszczeniu przycisku przewijanie ustaje. Markery utworu można przeciągać na osobnym pasku; podwójne kliknięcie otwiera edytor opisany w rozdziale 12. Nie zmienia to czasu ujęć.

### Mały edytor przy ujęciu
**Podwójne kliknięcie bloku** otwiera **Quick edit shot / Szybką edycję ujęcia** przy tym ujęciu, bez przewijania zegara. Działa też na krawędzi oraz ujęciu wybranym z gęstego podglądu. Zmień nazwę, opis, kamerę, wyjście i numer M/E/AUX, początkowy timecode oraz długość w klatkach. Wybierz gotową nazwę lub opis z projektowych list kamery (rozdział 5) albo wpisz własny tekst. Edytor pracuje na szkicu: dopiero **Save shot / Zapisz ujęcie** lub **Enter** zapisuje wszystkie pola razem. **Shift+Enter lub Option+Enter** w opisie dodaje wiersz. Całe zatwierdzenie daje jeden krok Undo.

**Escape**, **Cancel / Anuluj**, X oraz kliknięcie poza edytorem zamykają go i odrzucają niezapisane zmiany. Wyjście z pola nie zapisuje szkicu. **Full editor… / Pełny edytor…** przenosi szkic do pełnego okna bez zapisu. Tam ustaw przejście, Enabled, makro i zaawansowane opcje umieszczania, następnie wybierz Save shot albo Cancel.

Mały edytor używa dokładnej pozycji: kolizja na tym samym wyjściu jest odrzucana. Poprawna duża długość może przedłużyć tylko utwór właściciela, w zwykłych granicach następnego utworu i doby TC. Obowiązują blokada projektu i zgoda na edycję przy ARM. Zmiana lub usunięcie oryginału albo wczytanie projektu zamyka nieaktualny szkic; otwórz go ponownie dla bieżących danych. Zaznaczenie bloku innego utworu na całej setliście nie przesuwa zegara ani nie zmienia utworu realizacji. Szybkie pola Inspectora pozostają dostępne.

[image:docs/assets/v0.9.7/quick-editor-alternative-en.png|Mały edytor w interfejsie EN: Alternative camera i wyprzedzenie wyboru są dostępne bez pełnego okna. Enter zapisuje cały szkic, Full editor… przenosi go bez zatwierdzenia.|340]

**Podwójne kliknięcie pustej ścieżki** otwiera **Add shot** z kamerą, wyjściem i czasem tego miejsca. Menu dodawania timeline ma trzy opcje:

- **New shot... / Cmd+N** otwiera edytor przy głowicy.
- **Quick add at playhead / Cmd+Option+N** tworzy ujęcie z ustawieniami domyślnymi.
- **Add after selected shot...** przygotowuje początek przy końcu zaznaczonego bloku na tej samej trasie i kamerze.

### Co zrobić z zajętym zakresem
| Placement | Wynik |
| --- | --- |
| Keep requested position | Zachowuje wskazany początek; kolizja tej samej trasy wymaga poprawy przed zapisem. |
| Move to nearest free gap | Szuka w obecnym utworze; przedłuża go tylko, gdy ujęcie jest dłuższe niż cały utwór. |
| Replace this time range | Zastępuje zakres na tej trasie, przycinając lub dzieląc wcześniejsze bloki; Undo cofa całą zmianę. |

Kolizja proponuje Replace this time range. Sprawdź Placement: zastąpienie dotyczy tej trasy i utworu. Początek musi mieścić się w utworze, kamera nadal istnieć; dokładna długość może przedłużyć koniec. Preview i AUX używają CUT.

**Until next cut or song end** wylicza długość do następnego bloku tej trasy albo końca utworu. **Keep adding consecutive shots** zostawia okno: kolejny początek to koniec zatwierdzonego ujęcia. Wybierz następną kamerę; każde Save ma osobny Undo. Jeśli inne okno zmieni projekt lub ujęcie, ponownie otwórz edytor. Blokada edycji przy ARM nadal obowiązuje.


### Długie ujęcie
Pole **Duration · frames** przyjmuje całe liczby klatek, np. **10000**, bez separatorów: **1853**, nie 1.853 ani 1,853. Podpis pokazuje sekundy. W Inspector wpisujesz szkic; **Enter** lub wyjście z pola zatwierdza całą liczbę bez przycinania podczas pisania. Add/Edit shot zapisuje tę samą dokładną długość.

Jeśli koniec ujęcia wykracza poza utwór, zapis przedłuża tylko ten utwór. Przy Auto scene granicą jest początek następnego utworu; zawsze obowiązuje koniec doby TC. Następne utwory nie są przesuwane. Kolizja tej samej trasy lub przekroczenie granicy daje błąd i zachowuje wcześniejsze czasy; jawny Replace this time range nadal przycina/dzieli bloki. Jeden Undo cofa ujęcie i długość utworu razem.

**Until next cut or song end** oraz **Set duration to song end** korzystają z istniejącego końca utworu. W **User preferences > New shot duration · seconds** ustawisz domyślnie do **86400 sekund (24 h)**. Quick add zachowuje swoje zasady umieszczania i granicę doby TC.

### Przenoszenie bloku do innej kamery
W **Camera lanes / Tory kamer** złap środek ujęcia i przeciągnij go pionowo na tor innej kamery. Zmienia się kamera; **Program, Preview lub AUX wraz z numerem wyjścia pozostają takie same**. Przeciągnięcie po skosie zmienia również początek. Zwolnienie myszy zapisuje obie zmiany razem jako jeden krok Undo. Kamera docelowa wynika z kolejności widocznych torów, więc identyfikatory nie muszą być kolejnymi liczbami.

Środek i krawędzie bloku korzystają z przechwytywania myszy przez natywną warstwę okna. Lewa krawędź zmienia początek, zachowując koniec; prawa zmienia koniec. Pozostają minimum jednej klatki i ochrona przed kolizją. Podgląd pokazuje wynik do chwili puszczenia. Escape anuluje gest. Przy małym zoomie i Fit nadal można przeciągać czytelne bloki; przy gęstym podglądzie zaznacz ujęcie lub przybliż timeline, aby odsłonić jego krawędź.

### Przyciąganie do wskaźnika
Magnes uwzględnia granice sąsiednich bloków **oraz widoczny wskaźnik timeline**. Przy przesuwaniu wyrównuje początek lub koniec, a przy rozciąganiu wybraną krawędź. Tolerancja jest liczona w pikselach, po czym pozycja jest zaokrąglana do klatki projektu. Magnes nie znosi ochrony przed kolizją na tym samym wyjściu ani granic utworu i doby timecodu. Przyciąganie do beatów jest dodatkową opcją.

### Szybka edycja nazwy i opisu
W Inspectorze, edytorze ujęcia oraz komórkach nazwy/opisu w Cue list **dwuklik tekstu** rozpoczyna edycję. **Enter** zapisuje, **Escape** anuluje. W wielowierszowym opisie Inspectora **Shift+Enter lub Option+Enter** dodaje akapit bez zatwierdzania. Jedna zatwierdzona zmiana daje jeden krok Undo i nie przesuwa zegara, nie przeładowuje odtwarzacza ani nie zmienia ustawień miksera. Szkic dotyczący usuniętego ujęcia lub poprzedniego projektu nie zmieni nowego elementu.

Menu katalogów przy nazwie i opisie pozwalają wybierać gotowe teksty oraz wpisywać je ręcznie. Obie biblioteki opisuje rozdział 5. Czas, kamerę i wyjście zmienia się w zwykłych kontrolkach Inspectora lub pełnym edytorze. Projekt zablokowany hasłem nie pozwala na edycję; obowiązuje również wybrana polityka edycji przy ARM.


### Kopiowanie nazw i opisów z menu kontekstowego
Kliknij źródłowe ujęcie prawym przyciskiem i wybierz **Copy shot name / Kopiuj nazwę ujęcia**, **Copy shot description / Kopiuj opis ujęcia** albo **Copy name and description / Kopiuj nazwę i opis**. Kliknij prawym przyciskiem ujęcie docelowe i wybierz odpowiednie Paste / Wklej. Zmiana dotyczy **wyłącznie klikniętego ujęcia**, także przy zaznaczeniu kilku. Kamera, wyjście, początek, długość i pozostałe parametry pozostają. Łączne wklejenie zastępuje oba pola w jednym Undo.

Pojedyncze pola korzystają ze zwykłego tekstu: nazwę lub opis można wkleić także z innego edytora tekstowego. Polecenie łączące pola używa danych KosaEdit i wymaga wcześniejszego skopiowania pary. Zachowane są Unicode, akapity i puste pola. Pusty opis może więc wyczyścić opis docelowy. Wklejanie wymaga zgody na edycję i odrzuca nieaktualne ujęcie lub zastąpiony dokument. Kopiowanie jest operacją odczytu.

To osobne polecenia od **Cmd+C / Cmd+V**. Przy fokusie timeline Cmd+C kopiuje całe zaznaczone ujęcie albo grupę, a Cmd+V wstawia ją przy wskaźniku z nowymi ID i zachowaniem odstępów.

### Zaznaczanie i usuwanie kilku ujęć
W **Camera lanes** lub **Edit track** przeciągnij od **pustego miejsca w pasie ujęć**, aby narysować prostokąt zaznaczenia. Zaznaczone zostaną wszystkie bloki przecinające prostokąt. **Shift+przeciągnięcie** dodaje je do wcześniejszego zaznaczenia. **Shift+lewy przycisk myszy** dodaje albo usuwa jedno ujęcie; zwykłe kliknięcie przywraca pojedyncze zaznaczenie. Obwódki są widoczne także w gęstym podglądzie i Whole setlist. Główne ujęcie pozostaje celem Inspector i poleceń pojedynczego bloku.

Prostokąt zaczyna się w pustym pasie ujęć, poza blokiem, nagłówkiem, markerem i pasem reference video. Środek i krawędzie bloku zachowują przesuwanie i zmianę długości. **Escape** anuluje prostokąt i przywraca wcześniejsze zaznaczenie. Przeciągnięcie środka już zaznaczonego ujęcia zachowuje grupę i przesuwa ją razem w czasie, z niezmienionymi kamerami i wyjściami. Pojedynczy blok nadal można przenieść pionowo na inną kamerę.

Przy fokusie klawiatury timeline **Delete lub Backspace** usuwa zaznaczenie. **Cmd+Delete** i **Delete selected shots / Usuń zaznaczone ujęcia** w menu zaznaczonego bloku korzystają z tej samej grupy. Delete po kliknięciu prawym przyciskiem niezaznaczonego ujęcia usuwa to ujęcie. Jedno Undo przywraca całą grupę; długości utworów, markery i media zachowują czasy. Usuwanie podlega hasłu projektu i zgodzie na edycję przy ARM. Samo zaznaczanie nie przesuwa wskaźnika ani nie przełącza kamery.

[diagram:selection|Prostokąt od pustego pasa wybiera ujęcia; Shift uzupełnia zaznaczenie. Jedno usunięcie i jedno Undo obejmują całą grupę.]

### Przybliżanie i oddalanie
W **Camera lanes** albo **Edit track** kliknij ścieżkę, linijkę, blok lub etykietę kamery. Obwódka potwierdza aktywny timeline. Klawisz **+** lub **=** przybliża, **-** oddala; działa również klawiatura numeryczna i układ polski. Każde naciśnięcie zmienia skalę o współczynnik 1,25. W głównym oknie oraz Director dostępne są też przyciski z lupą i suwak **Zoom**.

Pola tekstowe, dialogi i inne kontrolki zachowują swoje klawisze. Zmiana zoomu jest dostępna przy **ARM, Follow LTC i REC**: dotyczy widoku, zachowując głowicę, szybkość i sterowanie wyjściami. Blokady ręcznego transportu pozostają w mocy.

**Wyrównanie Program/Preview przy zoomie (0.12.1):** długie bloki ujęć zachowują wspólną poziomą oś czasu w każdym wierszu, także gdy blok jest szerszy od przygotowanego fragmentu widoku. Starsze wersje mogły pokazać różne przesunięcia tych wierszy. Poprawka dotyczy geometrii wyświetlania: nie przesuwa początków/końców ujęć, nie zmienia tras wyjść ani nie przestawia zegara. Istniejący projekt nie wymaga przeliczania czasów.

### Follow zawsze pod ręką
**Follow** pozostaje widoczny w pasku timeline również przy wąskim oknie; aktywny stan ma wyróżnione tło/obramowanie. Przycisk steruje tylko podążaniem widoku za wskaźnikiem. Te same ustawienia są w Preferences > Timeline and playback > Follow playhead. Wyłączenie Follow nie zatrzymuje zegara, automatyki ani odtwarzania HyperDeck.

### Cały utwór lub setlista na ekranie
1. Wybierz **Selected song**, aby objąć bieżący utwór, albo **Whole setlist** dla wszystkich utworów ułożonych kolejno.
2. Naciśnij **Fit timeline / Dopasuj timeline** obok przycisków z lupą. Aplikacja dobiera skalę do dostępnej szerokości ścieżek, po odjęciu etykiet i z marginesem końca.
3. Po zmianie rozmiaru okna ponownie użyj Fit. Przybliż wybrany fragment przez + lub suwak.

Suwak jest logarytmiczny: obejmuje szczegóły krótkiego ujęcia, realizację trwającą wiele godzin i bardzo długie setlisty. Skala linijki zachowuje czytelne odstępy również po dopasowaniu pełnej doby. Fit dla pustego zakresu jest niedostępne.

Przy bardzo małej skali ujęcia tworzą kolorowy przegląd, a zaznaczone i aktywne ujęcie ma osobne podświetlenie. Kliknięcie wybiera rzeczywiste ujęcie w danym czasie i na danej trasie; dwuklik otwiera edycję, a dwuklik pustego miejsca dodawanie. Markery są cienkimi kreskami; kliknięcie kreski otwiera właściwy marker. Czytelne bloki i zaznaczone ujęcie zachowują uchwyty przy małym zoomie; przy gęstym podglądzie najpierw zaznacz blok lub przybliż timeline.

Director ma niezależny zoom i zakres. Projekt zapisuje oba ustawienia, również bardzo małą skalę przeglądu. Dopasowanie nie przesuwa utworów, markerów ani mediów i zachowuje absolutne TC.

### Kontroluj ukryte zaznaczenie
Pasek timeline pokazuje liczbę **zaznaczonych · ukrytych · utworów** dla całego zaznaczenia do edycji. Ukryte oznacza ukryty tor, inny utwór poza zakresem widoku albo ujęcie poza wyświetlanym fragmentem utworu. Licznik dotyczy zakresu prezentacji; sam blok poza poziomym obszarem okna nie jest automatycznie ukrytym zaznaczeniem.

Wybierz **Selection > Show selected**, aby odkryć wybrane tory i przewinąć widok do zaznaczenia. Jeśli zaznaczenie obejmuje ujęcie z innego utworu, widok przechodzi na **Whole setlist**. Bieżący utwór realizacji pozostaje wybrany; zmienia się tylko obszar/zoom i widoczność torów. To nawigacja widoku: **nie przestawia zegara realizacji**, nie zmienia czasów ujęć ani wyjść miksera.

**Remove hidden from selection** zachowuje widoczne zaznaczenie i usuwa tylko członkostwo ukrytych elementów; nie usuwa żadnego ujęcia. Ujęcie całkowicie poza własnym segmentem utworu pozostaje ukryte: Show selected nie naprawia czasów ani nie przedłuża granic utworu. Sprawdź liczniki przed grupowym Delete, przeciąganiem, wklejaniem i zbiorczą zmianą tekstów. Ukryte ujęcia pozostają zaznaczone do jawnego usunięcia z wyboru; blokady nadal odrzucają niedozwoloną edycję.

[diagram:hiddenSelection|Zaznaczenie i zakres widoku są osobne. Show selected odkrywa wybrane bloki bez przestawiania zegara realizacji.]

### Przesuwanie i ponowne użycie grupy
Zaznacz ujęcia przez Shift+klik lub prostokąt, następnie przeciągnij środek już zaznaczonego bloku. Cała grupa otrzymuje wspólne przesunięcie poziome, zachowując kamery i wyjścia. Podgląd pokazuje wynik przed puszczeniem. Magnes i ochrona przed kolizjami ograniczają całą grupę; jeden Undo przywraca stan sprzed operacji.

**Cmd+C** kopiuje grupę, a **Cmd+V** ustawia jej najwcześniejszy początek przy wskaźniku. Zachowane są odstępy, długości, kamery, wyjścia i metadane; każde wklejone ujęcie otrzymuje nowe ID. W trybie ręcznego utworu cała grupa musi mieścić się w wybranym utworze. Przy Auto scene każde ujęcie musi pasować do jednego jednoznacznego utworu docelowego. Kolizja, brak kamery, granica utworu/doby TC albo zablokowany tor odrzuca całą operację, bez częściowego wklejenia.

### Rolling, podział i precyzyjna korekta cięcia
Przytrzymaj **Option** podczas przeciągania wspólnej krawędzi dwóch stykających się ujęć tej samej trasy w tym samym utworze. Rolling wydłuża jedno i skraca drugie, zachowując skrajne granice oraz dalsze czasy. Każda strona ma co najmniej jedną klatkę. Zwykłe przeciągnięcie pozostaje niezależnym przycięciem.

Zaznacz lewe ujęcie i użyj **Option+Left/Right**, aby przesunąć wspólne cięcie o klatkę, albo **Option+Shift+Left/Right** o pięć. Następne ujęcie musi dokładnie przylegać na tej samej trasie i w tym samym utworze; polecenie nie przeskakuje przez lukę. Zwykłe strzałki nadal nawigują wskaźnikiem.

**Cmd+B** dzieli główne zaznaczone ujęcie wewnątrz jego zakresu przy wskaźniku. Prawa część zachowuje kamerę, trasę, nazwę i opis, zaczyna się od CUT oraz usuwa makro i zapytanie alternatywnej kamery, aby nie powtarzać efektów początku. Rolling, korekta i podział dają po jednym Undo i respektują zgodę na edycję.

[diagram:rolling|Rolling zmienia wspólne cięcie przy stałej łącznej długości; zwykłe strzałki nadal przesuwają wskaźnik.]

### Ukrywanie i blokowanie wybranych ścieżek
Otwórz **Timeline Options > Timeline lanes** albo **Preferences > Timeline and playback > Timeline lane visibility and editing locks**. Ustaw Visible i Locked dla całego wyjścia albo pary kamera/wyjście. Menu etykiety toru również pozwala ukrywać i blokować. **Show all lanes** i **Unlock all lanes** przywracają pełny obszar pracy.

Ukrycie dotyczy edytora: automatyka oraz REC ukrytej trasy nadal działają. Blokada edycji chroni jej ujęcia przed przesuwaniem, zmianą długości, kasowaniem, wklejaniem i inną edycją. Nie wyłącza fizycznego wyjścia i nie zastępuje uprawnień sterowania M/E/AUX. Projekt zapisuje te wybory. Przed zbiorczą operacją trzeba odblokować objęte nią tory albo zmienić zaznaczenie.

### Czytelna lista ujęć
**Cue list** pokazuje aktywne ujęcie całym podświetlonym wierszem i etykietą **ACTIVE**. Równoczesne ujęcia różnych wyjść mogą być aktywne razem. Zaznaczenie do edycji i aktywność realizacji mają oddzielne oznaczenia. Lista wskazuje planowane ujęcie; wynik wyjścia miksera nadal potwierdza Switcher status.

Wybierz Selected song albo Whole setlist. Pole wyszukiwania sprawdza utwór, kamerę, nazwę i notatki ujęcia oraz timecode; Route filtruje Program, Preview lub AUX. Filtr może ukryć aktywny wiersz. Follow the active cue przewija do nowego aktywnego ujęcia, preferując Program. Wyłącz je, gdy chcesz spokojnie przeglądać inne wpisy.

W User preferences dobierz wysokość wiersza, rozmiar tekstu i Strong active row highlighting. Możesz ukrywać kolumny; Status i Timecode pozostają dostępne. Przeciągaj nagłówki, aby zmieniać kolejność, oraz ich krawędzie, aby zmieniać szerokość. Wymiary i kolejność są zapisywane lokalnie, z projektem oraz w eksporcie preferencji. Kliknięcie wybiera ujęcie do Inspectora bez seek; dwuklik komórki nazwy lub opisu uruchamia szybką edycję tego tekstu.

Kliknij wiersz prawym przyciskiem → **Assign title**. Menu grupuje nazwy według list globalnych i przypisanych do kamery. **Edit title…** ma edytowalne pole rozwijane z pasującymi nazwami i ręcznym tekstem. Save/Enter zatwierdza; Cancel/Escape anuluje. Zmiana zachowuje zaznaczenie, utwór i timecode; nieaktualne okno wymaga ponownego otwarcia.

[image:docs/assets/v0.9.0/shot-editor.png|Pełny edytor łączy czas, wyjście, wybór kamery i nazwy z katalogu.]

## 7. Skróty i workflow pracy na timeline
### Dostosuj mapę skrótów timeline
Tabele w tym rozdziale pokazują **domyślne przypisania**. W **Preferences > Keyboard shortcuts > Custom timeline shortcuts** zmienisz każdą z **36 akcji timeline**: transport, nawigację klatka/cięcie, zoom, tworzenie/kopiowanie/wklejanie/usuwanie/podział ujęć, ripple i zwykły trim, korektę wspólnego cięcia oraz opisy i ulubione.

1. Kliknij przypisanie przy akcji. Wybierz **Key** i dowolne połączenie **Control, Option, Shift i Command**. Edytor pokazuje wynikową kombinację.
2. Konflikt wskazuje akcję używającą danej kombinacji. Zarezerwowane polecenia macOS/aplikacji są odrzucane. Wybierz inną kombinację, aby odblokować **Save**; odrzucony szkic nie zastępuje aktywnej mapy.
3. **Default** przywraca domyślny skrót danej akcji w edytorze; Save go zatwierdza. **Reset timeline shortcuts** przywraca całą własną mapę timeline. Polecenia menu aplikacji, np. Save, Minimize i ARM/DISARM, pozostają osobną listą.
4. Zapisz projekt, aby zachować jego konfigurację. **Export user preferences…** obejmuje mapę, a **Import user preferences…** ją odtwarza. Starsze projekty/preferencje używają dotychczasowych domyślnych klawiszy. Błędne/konfliktowe nadpisania z importu wracają do poprawnych domyślnych klawiszy. Sprawdź przypisania przed próbą.

Własne polecenia wymagają fokusu klawiatury timeline. Pola tekstowe, tabele, dialogi i inne okna zachowują zwykłe pisanie/skróty. Duży podgląd wideo używa własnych klawiszy wstecz/pauza/w przód, gdy fokus ma obraz. Zmiana klawisza nie nadaje uprawnień i nie omija Follow LTC, holdover, REC ani blokad projektu/torów. Przełącznik skrótów opisów nadal steruje opisami i ulubionymi. Aby zamienić dwie zajęte kombinacje, najpierw przenieś jedną akcję na wolny poprawny skrót, a potem przypisz drugą.

[image:docs/assets/v0.12.0/shortcut-conflict-en.png|Edytor skrótu: L dla odtwarzania wstecz koliduje z bieżącym klawiszem w przód. Save pozostaje niedostępne; Default przygotowuje domyślne przypisanie. Prywatne natywne okno testowe EN.|190]

[diagram:customShortcuts|Wybierz klawisz i modyfikatory, rozwiąż konflikty/rezerwacje i zapisz. Każda akcja zachowuje możliwość użycia domyślnego przypisania.]

### Nadaj fokus klawiatury timeline
Kliknij tor, linijkę, ujęcie lub etykietę kamery w Camera lanes albo Edit track. Ramka i podpowiedź potwierdzają aktywny obszar. Kliknięcie pola tekstowego przekazuje mu klawiaturę; zakończ lub anuluj wpisywanie, zanim wrócisz do skrótów montażowych. Dialogi i inne okna zachowują własną obsługę. Cmd+C/V kopiuje i wkleja tekst, gdy aktywne jest pole, albo dane ujęcia, gdy aktywny jest timeline.

### Nawigacja, zoom i dodawanie ujęć
| Klawisz | Działanie | Zastosowanie |
| --- | --- | --- |
| Lewo / Prawo | Jedna klatka wstecz / w przód | Wyrównanie cięcia do akcentu muzycznego. Przytrzymanie powtarza kroki. |
| Góra / Dół | Poprzedni / następny początek włączonego ujęcia | Przegląd cięć. Równoczesne początki na różnych wyjściach to jedna pozycja. |
| + lub = / - | Przybliżanie / oddalanie o 1,25 | Dokładne krawędzie albo podgląd całości. Działa też blok numeryczny. |
| Przycisk Fit timeline | Dopasowanie utworu albo całej setlisty | Obejrzyj całość, następnie przybliż obszar edycji. |
| Dwuklik ujęcia | Mały edytor przy bloku | Typowe pola; Enter zapisuje całość, Escape anuluje. |
| Cmd+N | Edytor nowego ujęcia przy wskaźniku | Wybór kamery, wyjścia i opisu przed zapisem. |
| Cmd+Option+N | Szybkie dodanie z wartościami domyślnymi | Szybkie budowanie kolejnych cięć. |
| Cmd+D | Duplikowanie zaznaczonego ujęcia | Zwykłe zasady umieszczania kopii, inne niż dokładne wklejenie przy wskaźniku. |

### Zaznaczanie, schowek i edycja cięcia
| Klawisz | Działanie | Praktyczne użycie |
| --- | --- | --- |
| Shift+klik / Shift+przeciągnięcie | Zmiana / uzupełnienie zaznaczenia ujęć | Prostokąt zaczynaj w pustym pasie ujęć. |
| Delete / Backspace / Cmd+Delete | Usunięcie zaznaczonych ujęć | Jedno Undo przywraca grupę; fokus timeline oddziela to od edycji tekstu. |
| Cmd+C / Cmd+V | Kopia ujęcia/grupy; najwcześniejszy początek przy wskaźniku | Odstępy, kamery i trasy zachowane; jeden Undo. |
| Cmd+B | Podziel główne ujęcie przy wskaźniku | Prawa część używa CUT, bez ponownego makra i alternatywy. |
| Option+Left / Right | Przesuń wspólne cięcie o -1 / +1 klatkę | Jedno ujęcie krótsze, sąsiednie dłuższe. |
| Option+Shift+Left / Right | Przesuń wspólne cięcie o -5 / +5 klatek | Szybsza korekta bez zmiany dalszych czasów. |
| Cmd+Z / Cmd+Shift+Z | Undo / Redo | Jeden gest lub zatwierdzona edycja to jeden krok. |

Góra/Dół służą do **nawigacji zegara**, a nie do zmiany kamery. Kamerę zmienia pionowe przeciągnięcie myszką. Przejście do cięcia wybiera pozycję ściśle wcześniejszą/późniejszą, pomija wyłączone bloki i uwzględnia początki ujęć, nie ich końce. W widoku jednego utworu pozostaje w jego granicach; cała setlista pozwala przejść do poprzedniego/następnego utworu, zachowując jego rzeczywisty TC, również przy powtarzających się zakresach.

### Kopiuj, ustaw pozycję, wklej
1. Zaznacz ujęcie, kliknij jego obszar timeline i użyj Cmd+C.
2. Wybierz utwór docelowy, ustaw wskaźnik na wolnym początku i naciśnij Cmd+V.
3. Sprawdź kamerę, wyjście i pełną długość. Wklejenie zachowuje nazwę, opis, włączenie, alternatywę, przejście oraz makro, ale nadaje nowy UUID ujęcia i nowy początek.

[diagram:clipboard|Kopia zachowuje parametry ujęcia. Wklejenie używa bieżącego utworu i rzeczywistej pozycji wskaźnika; wyjście pozostaje takie samo.]

Schowek zawiera dane ujęcia KosaEdit. Można je wkleić tylko do tego samego projektu i formatu klatek, gdy użyte kamery nadal istnieją. Kolizja odrzuca całą operację; wklejenie nie nadpisuje ani nie przesuwa innych ujęć. Do świadomego zastąpienia zakresu służy **Replace this time range / Zastąp ten zakres** w pełnym edytorze. Kopia jest odczytem i może działać przy ARM lub blokadzie projektu; wklejenie wymaga zgody na edycję.

### Q/W: ripple trim do wskaźnika
Zasada odpowiada [ripple trim w Adobe Premiere Pro](https://helpx.adobe.com/ph_fil/premiere-pro/how-to/dynamic-trimming.html). **Q** usuwa czas od najbliższej poprzedniej granicy montażowej do wskaźnika; **W** od wskaźnika do najbliższej następnej granicy. Udana operacja zamyka przerwę, przesuwając późniejsze ujęcia objęte zakresem wcześniej. Granice obejmują początki i końce ujęć na wybranych wyjściach, również wyłączone ujęcia i granice utworu.

| Zakres | Co się zmienia |
| --- | --- |
| Wszystkie wyjścia w tym utworze - domyślnie | Wszystkie zakresy Program, Preview i AUX w bieżącym utworze są przycinane/przesuwane razem. Późniejsze markery przesuwają się wcześniej; markery z usuniętego przedziału trafiają na granicę złączenia. Z przypisanym wideo początek i długość utworu pozostają stałe; bez wideo utwór się skraca. Inne utwory zachowują bezwzględny TC. |
| Tylko zaznaczone wyjście | Zaznacz ujęcie wskazujące trasę. Przesuwają się tylko ujęcia tego wyjścia. Inne wyjścia, długość utworu, markery i media zachowują wcześniejsze czasy. |

[diagram:ripple|Kolor pomarańczowy oznacza usuwany przedział. Q skraca początek ujęcia przed wskaźnikiem; W skraca koniec za wskaźnikiem. Późniejsze bloki zamykają przerwę.]

**Przykład przy 25 fps:** blok trwa od 00:00:10:00 do 00:00:20:00, a wskaźnik jest przy 00:00:12:00. Q usuwa 50 klatek początku i cofa późniejsze ujęcia wybranego zakresu o 50 klatek. W usuwa 200 klatek do końca i zamyka większy przedział. Cmd+Z pozwala porównać poprzedni montaż. Na dokładnej granicy Q/W szuka granicy ściśle poprzedniej/następnej.

### Q/W z reference video: zmiana ujęć, zachowanie medium
**Wideo nie blokuje Q/W tylko dlatego, że przechodzi przez miejsce edycji.** Wyszukiwanie granic ujęć ignoruje tor wideo. Q/W nie tnie, nie przesuwa, nie usuwa ani nie podmienia pliku, proxy, metadanych, Source In/Out i pozycji na timeline. Segment wideo przechodzący przez usunięty czas ujęć pozostaje bez zmian. Dotyczy to także starszego przypisania `videoPath`, brakującego lub nieodtwarzalnego pliku oraz MXF bez odczytanego TC. Nadal obowiązuje zwykła walidacja danych projektu.

Przy przypisanym wideo ripple wszystkich wyjść **zachowuje początek i długość utworu**. Późniejsze bloki oraz markery przesuwają się wcześniej, podczas gdy wideo i jego dźwięk pozostają w pierwotnych czasach. Na końcu utworu może więc pozostać dłuższy fragment bez ujęć. Gdy ten utwór ma również przypisany oddzielny plik audio, jego przypisanie pozostaje bez zmian i nie blokuje edycji.

[diagram:referenceRipple|Q usuwa w tym przykładzie dwie sekundy z czasu ujęć. Tor wideo i 30-sekundowy zakres utworu pozostają stałe. W zachowuje media według tej samej zasady.]

**Przykład:** przypisz ciągłą referencję koncertu od 00:00:00:00, ustaw wskaźnik przy 00:00:12:00 wewnątrz bloku kamery od 10. do 20. sekundy i naciśnij Q. Przy 25 fps zamyka się 50 klatek czasu ujęć. In, Out i pozycja wideo, koniec utworu oraz późniejsze utwory pozostają bez zmian. Obejrzyj nowe cięcia względem stałego nagrania przez L/K i strzałki.

Dla utworu **bez wideo** ripple wszystkich wyjść nadal skraca jego długość. Samodzielny plik audio w takim utworze nadal blokuje ten tryb; użyj Tylko zaznaczone wyjście albo Option+Q/W. Ripple pojedynczego wyjścia zawsze zachowuje inne wyjścia, markery, długość utworu i media.

### Option+Q / Option+W: przycinanie bez zamykania czasu
Zaznacz ujęcie i umieść wskaźnik ściśle wewnątrz niego. **Option+Q** przesuwa początek do wskaźnika, zachowując koniec. **Option+W** przesuwa koniec do wskaźnika, zachowując początek. Nie przesuwają późniejszych ujęć, innych wyjść, granic utworu, markerów ani mediów. Używaj ich do celowych przerw albo gdy TC i wideo muszą pozostać niezmienione.

### Krótki workflow montażu koncertu
1. Kliknij timeline, naciśnij Fit, potem L, aby obejrzeć materiał przy 1x.
2. K zatrzymuje w okolicy cięcia. Lewo/Prawo ustawia dokładną klatkę.
3. Cmd+N otwiera nowe ujęcie; wybierz kamerę i opis z katalogu.
4. Przesuń blok pionowo do innej kamery, zachowując wyjście. Rozciągnij krawędź do wskaźnika z magnesem.
5. Skopiuj użyteczne ujęcie, przejdź strzałką Dół lub linijką do wolnego zakresu i wklej.
6. Option+Q/W przycina lokalnie. Przed Q/W świadomie wybierz zakres, ponieważ ripple może zmienić czas na dodatkowych wyjściach.
7. Uruchom Project check, obejrzyj wynik przez J/L i zapisz. ARM włącz po sprawdzeniu uprawnień wyjść.

### Dostępność podczas realizacji
| Operacja | ARM | Follow LTC / holdover | REC przełączeń | Blokada hasłem |
| --- | --- | --- | --- | --- |
| Zoom / Fit / widok | Działa | Działa | Działa | Działa jako podgląd |
| J/K/L / klatki i cięcia | Działa; obowiązuje polityka seek | Zablokowane | Zablokowane | Transport pozostaje dostępny |
| Przeciąganie / nowe / wklej / ripple | Tylko przy zgodzie na edycję z ARM | Nawigacja ripple/trim zablokowana | Nawigacja ripple/trim zablokowana | Zablokowane |
| Kopia ujęcia / nazwy / opisu | Odczyt | Odczyt | Odczyt | Odczyt |
| Prostokąt / zaznaczanie Shift | Dostępne | Dostępne | Dostępne | Dostępne jako wybór do podglądu |
| Usunięcie grupy / wklejenie tekstu | Przy zgodzie na edycję ARM | Obowiązuje zgoda na edycję | Obowiązuje zgoda na edycję | Zablokowane |

Skróty przycinania najpierw sprawdzają wynik, następnie zatrzymują wewnętrzny zegar i zapisują jedną zmianę. Błąd zachowuje wcześniejsze czasy. Q/W oraz Cmd+N/C/V nie powtarzają się po przytrzymaniu; strzałki i zoom mogą się powtarzać. Przed nawigacją ręczną zakończ Follow LTC albo REC przełączeń. Sam monitor wejścia LTC nie blokuje transportu.

Edycja myszką, dodawanie i wklejanie używają zgody na edycję projektu i nie mają wszystkich blokad skrótów transportu. Przy **Allow editing while armed / Zgodzie na edycję z ARM** oraz odblokowanym projekcie edycja może pozostać dostępna przy LTC albo zapisie przełączeń. Q/W, Option+Q/W, strzałki i J/K/L nadal wymagają nawigacji zegarem ręcznym. Przed przebudową utworów lub źródeł zakończ REC przełączeń.

### Skróty ogólne
| Skrót | Działanie |
| --- | --- |
| Cmd+, | Jedno okno Preferences z wyszukiwaniem |
| Cmd+Shift+N / Cmd+O | Nowy projekt / Otwórz projekt |
| Cmd+S / Cmd+Shift+S | Zapisz / Zapisz jako |
| Cmd+Shift+Space / Cmd+. | ARM-DISARM / DISARM |
| Space / Cmd+Shift+R | Start-stop wewnętrznego zegara / Wznów automatykę |
| Cmd+R / Cmd+Option+R | REC przełączeń / Nagrywanie MOV z wejścia |
| Cmd+1 do Cmd+9 | Ręczne CUT kamer 1-9 na Program M/E 1 |
| Cmd+Shift+M / Cmd+Shift+L | Dodaj marker / Menedżer setlisty |
| Cmd+Shift+F | Sam timeline / Przywróć układ |
| Cmd+M / Cmd+Option+Return | Minimalizuj / Maksymalizuj-przywróć główne okno |
| Cmd+Option+L | Zablokuj projekt / Otwórz odblokowanie hasłem |

[note:Okno a bezpieczeństwo projektu|Minimalizacja, maksymalizacja i Focus timeline nie zatrzymują zegara ani automatyki. K zatrzymuje wewnętrzny zegar, zachowując ARM; DISARM blokuje następne komendy automatyczne. Wybierz działanie zgodne z intencją.]


### Odtwarzanie ze skrótów klawiaturowych
Kliknij ścieżkę, linijkę, blok albo etykietę kamery w **Camera lanes** lub **Edit track**; obwódka i podpowiedź potwierdzają fokus. **L** startuje naprzód przy 1x, a kolejne naciśnięcia zwiększają szybkość: **1x, 1,25x, 1,5x, 2x, 3x, 4x, 6x, 8x**. **J** daje tę samą drabinkę wstecz. Kolejne naciśnięcia przy 8x zachowują limit. Minus wskazuje kierunek wstecz.

**Przeciwny klawisz najpierw zwalnia:** podczas +4x naciśnięcia J dają +3x, +2x, +1,5x, +1,25x i +1x; dopiero następne J odwraca na -1x. Podczas wstecz L działa analogicznie. Przy 1x przeciwny klawisz zmienia kierunek na 1x.

**K** pauzuje w bieżącej pozycji, zachowując ułamek klatki i ARM; przy uzbrojeniu uzgadnia wyjścia z pozycją pauzy. Pierwsze J lub L po K zaczyna przy 1x. Wstecz przy zerowym TC następuje pauza zamiast przejścia na koniec doby.

Przytrzymanie J albo L nie uruchamia drabinki przez powtarzanie klawiszy macOS. Każdy krok wymaga osobnego naciśnięcia. Kliknięcie innego obszaru oddaje fokus. Pola tekstowe, Cue list, dialogi i okna operatora zachowują własną klawiaturę. Follow LTC, holdover i REC przełączeń blokują J/K/L; samo monitorowanie LTC ich nie blokuje.

### Wstecz i sterowanie mikserem
**J/K/L zachowuje stan uzbrojenia.** Przy ARM odtwarzanie wstecz ustawia zaplanowaną kamerę na przypisanych Program, Preview, dodatkowych M/E i AUX. Przy zmianie aktywnego ujęcia wykonuje CUT zamiast odwracania przejścia i nie uruchamia makr. Respektuje uprawnienia Output control. W lukach nadal obowiązuje Hold lub BLACK; BLACK wykonuje pojedynczy CUT przy wejściu w lukę. Pauza przy zerowym timecodzie również zachowuje ARM.

Zmiana kierunku anuluje zaległe polecenia i wyrównuje wyjścia do bieżącej pozycji przez jednorazowy CUT, bez makra. Dalsze odtwarzanie naprzód używa zwykłych przejść i makr przy kolejnych granicach. J i L nie uzbrajają ani nie wznawiają automatyki, jeśli była rozbrojona lub wstrzymana przez operatora: użyj ARM albo Resume. Przy polityce wznowienia na następnym ujęciu odtwarzanie wstecz czeka na wejście w poprzednie ujęcie, niezależnie dla każdej przejętej trasy. Oczekiwanie nie ustawia BLACK w luce na ręcznie przejętej trasie.

Wideo referencyjne używa kierunku timeline i wybranego tempa przy dostępnym odtwarzaniu natywnym. Wstecz audio podglądu jest wyciszone; powrót naprzód przywraca wybór Mute reference audio operatora. Jeśli kodek nie obsługuje ciągłego odtwarzania wstecz, podgląd nadąża przez seek do pozycji zegara. Płynność obrazu tego wariantu zależy od kodeka, materiału i komputera. Przytrzymane przyciski + lub - w Show control zachowują kierunek wstecz i chwilowo zmieniają jego szybkość.

[diagram:shuttle|Każdy stopień J/L wymaga osobnego naciśnięcia. K zatrzymuje; pierwsze J/L po K zaczyna od 1x.]

### Dogonienie lub zwolnienie wewnętrznego zegara
Na pasku transportu lub w **Show control > Playback speed** wybierz **0,25x, 0,5x, 0,75x, 1x, 1,25x, 1,5x, 2x, 3x, 4x, 6x lub 8x**. Przycisk 1x wraca do zwykłej szybkości. Zmiana zachowuje bieżącą pozycję i ułamek klatki; nie wykonuje skoku ani nie uruchamia zatrzymanego zegara. Timecode, płynny wskaźnik i podążanie timeline korzystają z tego tempa. Wideo używa wybranej szybkości przy dostępnym odtwarzaniu natywnym.

Przytrzymaj **przycisk + albo - w Show control**, aby chwilowo przyspieszyć lub zwolnić wybraną szybkość o procent ustawiony w preferencjach. Domyślne 5% przy 1x daje 1,05x albo 0,95x, w granicach 0,25-8x i z zachowaniem kierunku. Puszczenie, utrata aktywnego okna lub otwarcie dialogu kończy chwilową zmianę. Stop i seek również ją anulują. Przyciski początku i końca utworu ułatwiają ręczne przygotowanie pozycji; strzałki timeline nadal przesuwają o klatkę lub cięcie.

Sterowanie szybkością jest niedostępne podczas Follow LTC, holdover i REC przełączeń. Sam monitor LTC nie blokuje go. Wczytanie projektu, zmiana fps, rozpoczęcie podążania za LTC lub REC wracają do 1x. Długość fizycznego MIX na mikserze pozostaje liczbą klatek ustawioną w ujęciu; nagrywanie live A/V zachowuje czas swoich próbek.

### Szybkie opisywanie ujęć: siedem połączonych narzędzi
Otwórz **Timeline > Shot description workspace…** albo użyj przycisku tekstu ze znacznikiem na pasku timeline. Centrum opisów łączy **Queue**, **Sequential**, **Batch**, **Favorites** i **Composer**. Menu ujęcia zawiera też **Describe shot**. Zapis nazw i opisów zachowuje czasy ujęć i trasy wyjść. Jawna nawigacja po ujęciach Queue / Sequential może przestawiać wskaźnik zgodnie z zasadami poniżej.

| Domyślny skrót z fokusem na timeline | Działanie |
| --- | --- |
| Cmd+Shift+D | Szybka paleta opisu przy zaznaczonym bloku. |
| Cmd+Shift+E | Centrum opisywania ujęć. |
| Cmd+Shift+P | Kopiowanie wcześniejszego opisu tej kamery w utworze. |
| Cmd+Control+1 do 9 | Wstawienie ulubionego z danego slotu i kamery. |
| Góra / Dół w palecie | Wybór wyniku wyszukiwania. |
| Enter w narzędziu opisów | Zastosowanie; w trybie Sequential przejście do kolejnego ujęcia. |
| Shift+Enter w wielowierszowym polu opisu | Nowy wiersz. |
| Escape w palecie | Zamknięcie bez zastosowania szkicu. |

Poszczególne klawisze D/E/P i ulubionych ustawisz w **Preferences > Keyboard shortcuts > Custom timeline shortcuts**; sekcja opisów pozwala wyłączyć ich skróty. Starsze preferencje modyfikatorów **Cmd+Shift**, **Cmd+Option**, **Cmd+Control** i **Control+Option** pozostają zgodne, a obecny edytor pozwala nadać każdej akcji osobny klawisz i modyfikatory. Mapa jest zapisywana lokalnie, w konfiguracji projektu i przenośnym eksporcie preferencji; teksty, sloty i przypisania ulubionych należą bezpośrednio do projektu. To polecenia z fokusem na timeline: pole tekstowe zachowuje pisanie, zaznaczanie i zwykłe skróty. Cmd+C/V na timeline kopiuje i wkleja całe zaznaczone ujęcie albo grupę. J/K/L, strzałki i Q/W zachowują dotychczasowe znaczenie poza polami opisu.

[diagram:descriptionWorkflow|Wyszukaj przypisane instrukcje, zapisz szkic i przechodź między ujęciami; dozwolona nawigacja ustawia wskaźnik na wybranym ujęciu.]

[image:docs/assets/v0.11.1/description-queue.png|Centrum opisów 0.11.1: widoczne listy tytułów i opisów kamery, wielowierszowy szkic oraz wskazówka nawigacji. Prywatne natywne okno testowe EN; urządzenia są atrapami.|340]

### Wyszukaj opis przypisany do kamery
Zaznacz blok i naciśnij **Cmd+Shift+D** albo wybierz **Describe shot > Quick shot description…**. Wyszukaj tekst w przypisanych listach kamery, ulubionych i ostatnio użytych opisach. Strzałkami wybierz wynik i zatwierdź Enterem. Paleta kopiuje pełny tekst do ujęcia, bez trwałego powiązania z biblioteką. Można też wpisać własny opis. Pusty tekst świadomie czyści opis. Escape odrzuca bieżący szkic.

Ulubione i ostatnie wybory respektują przypisanie do kamery; ulubiony globalny jest dostępny dla każdej. Historia jest ograniczoną częścią danych projektu. Zmiana ulubionego lub listy nie zmienia wcześniej opisanych ujęć. Pełne edytory i Inspector nadal pozwalają wpisywać tekst i wybierać go z biblioteki. Podczas nowego wyszukiwania poczekaj na pasujące wyniki przed wyborem; ręczny tekst pozostaje dostępny.

[image:docs/assets/v0.10.0/description-palette.png|Paleta wyszukuje ulubione, ostatnie opisy i listy przypisane do kamery. Pełny tekst można też wpisać ręcznie. Prywatne okno testowe z interfejsem EN.|430]

### Wybierz tytuł lub opis z list kamery
W **Queue** i **Sequential** użyj widocznych menu **Choose a shot name** i **Choose a shot description** przy polach szkicu. Pokazują listy projektu przypisane do kamery wybranego ujęcia, także listy globalne. Wybór tytułu wypełnia szkic nazwy, a wybór opisu kopiuje cały tekst wraz z akapitami. Każde pole można dalej zmieniać ręcznie. **Save / Enter** zatwierdza szkic; sam wybór z listy nie zapisuje, nie przechodzi dalej ani nie przewija. Bibliotekę i przypisania kamer zmienisz przez **Timeline > Manage shot name lists…** albo **Timeline > Manage shot description lists…**. Przycisk **Description lists…** w centrum opisów otwiera bibliotekę opisów.

W **Batch** menu tytułów i opisów pokazują wyłącznie listy dostępne dla **każdej kamery** występującej w zapamiętanym zaznaczeniu. Lista przypisana tylko jednej z kilku wybranych kamer jest pomijana. Wybierz tekst, włącz pola przeznaczone do zastąpienia i zatwierdź całą grupę. Puste lub niedostępne menu nie oznacza utraty biblioteki: sprawdź listy projektu i przypisania kamer. Favorites i Composer zachowują własny sposób pracy.

### Opisz kolejne ujęcia ze wskaźnikiem podążającym za wyborem
Otwórz **Describe consecutive shots…**, wybierz zakres utworu/kamery i wskaż ujęcie. W **Queue / Sequential** wybór wiersza, **Previous / Next** oraz przejście po **Apply and next** ustawia wskaźnik timeline na **początku ujęcia we właściwym utworze**. Dotyczy to także kolejki przechodzącej między utworami. **Apply and next** najpierw zapisuje bieżący szkic, następnie przechodzi dalej; fokus pozostaje w edytorze opisu. Zapisz szkic przed opuszczeniem niezapisanej zmiany.

Nawigacja respektuje zwykłe zasady ręcznego seek: **Follow LTC / holdover, REC przełączeń i blokady edycji** mogą ją zablokować. Nie zatrzymuje synchronizacji LTC ani nagrywania, nie nadaje zgody na edycję pod ARM i nie włącza **Follow**. Pod ARM obowiązuje dotychczasowa polityka seek; dozwolone przestawienie może wpłynąć na sterowane wyjścia. Przed nawigacją w realizacji sprawdź stan pracy. Przełącznik Follow zachowuje ustawienie, więc wyłączone podążanie widoku pozostaje wyłączone.

**Sam zapis tekstu nie przestawia zegara.** Zatwierdzanie Batch, ulubionych, Composer oraz **Copy previous camera description** również zachowuje pozycję. Tylko wymienione jawne polecenia nawigacji po ujęciach żądają seek. Prędkość odtwarzania zachowuje się zgodnie ze zwykłą obsługą ręcznego seek.

[image:docs/assets/v0.11.1/description-sequential.png|Sequential 0.11.1: wybór tytułu i pełnego opisu z list, zapis oraz przejście do następnego ujęcia. Wskaźnik podąża przy dozwolonej nawigacji. Prywatne natywne okno testowe EN.|340]

**Copy previous camera description** przyspiesza powtarzające się ustawienia. Wyszukuje wcześniejsze opisane ujęcie tej kamery w tym samym utworze, pomijając pośrednie ujęcia innych kamer. Kopiuje tylko opis. Nie zawija do końca utworu ani nie zmienia wcześniejszego ujęcia.

### Zbiorcza zmiana z jednym Undo
Zaznacz ujęcia przez Shift+klik albo prostokąt i wybierz **Edit selected shot texts…**. Menu ujęcia ma też **Select this camera's shots in song**. Wskaż zastąpienie nazwy, opisu lub obu pól; niezaznaczone pola pozostają bez zmian. Zastosowanie zmienia wszystkie zapamiętane cele atomowo i tworzy jeden krok Undo. Puste zaznaczone pole świadomie je czyści.

Zbiorcza edycja zachowuje swoje cele mimo postępu odtwarzania. Jeśli zmienił się projekt, sesja dokumentu albo edytowane ujęcie, otwórz edytor ponownie i sprawdź zaznaczenie. Blokada hasłem i **Allow editing while armed** obowiązują także tutaj. Cmd+Z przywraca całą grupę, a Cmd+Shift+Z ponawia zmianę.

[image:docs/assets/v0.10.0/description-batch.png|Batch zachowuje grupę celów do edycji. Włącz wyłącznie zastępowane pola; Apply tworzy jeden krok Undo. Prywatne okno testowe.|340]

### Zbuduj instrukcję i używaj jej ponownie
**Composer** łączy **Subject > Shot size > Movement > Notes**, czyli temat, plan, ruch i uwagi, w zwykły edytowalny tekst, np. `Wokal · Zbliżenie · Powolny najazd · Trzymaj do końca frazy`. Zmień banki zwrotów projektu zgodnie ze słownictwem realizacji. Puste elementy są pomijane. Sprawdź wynik, następnie zastosuj go do ujęcia/zaznaczenia albo zapisz jako ulubiony.

**Favorites** przechowuje nazwę instrukcji, tekst, przypisanie do kamer i opcjonalny slot 1-9. Slot może mieć różne instrukcje dla różnych kamer, jeśli przypisania się nie nakładają. Globalny ulubiony zajmuje go dla wszystkich kamer. Niejednoznaczne przypisania skrótów są odrzucane. Skrót dotyczy bieżącego zaznaczenia; grupa różnych kamer wymaga wspólnego pasującego ulubionego. Przyciski Stream Deck mogą korzystać z odpowiedniej akcji Companion.

Projekt obsługuje **128 ulubionych**, z nazwami od 1 do 80 znaków i opisami od 1 do 4096 znaków / maksymalnie 65 536 bajtów UTF-8. Historia przechowuje do **12 opisów na kamerę** i **512** wpisów w projekcie. Każdy z czterech banków kreatora przyjmuje **128 fraz**, po maksymalnie **256 znaków / 4096 bajtów UTF-8**. W edytorze banku wpisuj po jednej frazie w wierszu. Ulubione i historia zachowują akapity; użyta fraza tworzy zwykły edytowalny tekst ujęcia.

[image:docs/assets/v0.10.0/description-favorites.png|Ulubione przypisane do kamer i współdzielone sloty skrótów. Zapisz bibliotekę, a następnie projekt. Prywatne okno testowe.|340]

[image:docs/assets/v0.10.0/description-composer.png|Kreator: edytowalne elementy instrukcji tworzą zwykły tekst ujęcia. Edit project phrase banks rozwija konfigurację słownictwa projektu.|340]

### Dokończ ujęcia wymagające pracy
**Queue** filtruje brak opisu, roboczą/ogólną nazwę i ręczne **Flag description for review**. Łącz kryteria oraz wybierz zakres utworu/kamery. Ujęcie z kilkoma powodami pojawia się raz. Liczniki pokazują wykonane i pozostałe zadania w danym zakresie; wyłączenie filtra zmienia kolejkę, bez zmiany ujęcia.

Wybierz pozycję do podglądu/edycji i przejścia do jej początku, gdy ręczna nawigacja jest dozwolona. Użyj Previous/Next lub Sequential, żeby przejść przez wyniki. Zastosowanie gotowego opisu może zdjąć flagę kontroli; menu pozwala ją także nadać lub usunąć. Ulubione, ostatnie wybory, banki zwrotów i flagi są zapisywane/odzyskiwane w `.kosaedit`; stare pliki otrzymują puste/domyślne dane centrum opisów. Wyszukiwanie i niezapisane szkice nie są zawartością projektu.

[note:Sprawniejsza próba|Przygotuj ulubione i listy kamer przed realizacją. Zaznacz wszystkie ujęcia jednej kamery, użyj Batch do wspólnych instrukcji, a Queue i Sequential do wyjątków. Zapis tekstu nie rekonfiguruje zegara ani nie przeładowuje mediów. Jawna nawigacja Queue / Sequential używa zabezpieczonego seek do wybranego ujęcia. To zasada działania, nie deklaracja zmierzonego FPS ani opóźnienia fizycznego miksera.]


## 8. Setlista i timecode utworów
### Zmiana początku, długości i tempa
Otwórz **Timeline > Setlist manager** lub **Cmd+Shift+L**. Wybierz utwór z lewej listy. Zmień Song name, Start timecode, Duration albo End timecode oraz Tempo · BPM. Przełącznik długości utrzymuje odpowiadającą jej wartość końca. Save song zatwierdza; Revert fields odczytuje zapisane wartości. Go to song wybiera utwór na timeline.

**When changing start timecode** ma dwa tryby:

- **Move shots, markers and media with song** przesuwa ujęcia, markery i pozycję wideo o dokładnie tę samą liczbę klatek. Dla początku 01:00:00:00 zmienionego na 01:01:00:00 ujęcie 01:00:05:00 przechodzi na 01:01:05:00. Source In/Out pliku pozostaje bez zmian. To ustawienie jest domyślne.
- **Change song boundaries only** zmienia zakres utworu, zachowując absolutne adresy jego zawartości. Przydatne przy dopasowaniu granic do już zarejestrowanych cięć. Ujęcia i markery poza nowym zakresem wymagają poprawy przed zapisem projektu lub ARM.

Starsze przypisanie tylko przez audioPath podąża za początkiem utworu. Pozycjonowany klip ma osobny początek timeline i źródłowe In/Out: **Move contents** przesuwa położenie razem z utworem, a **Change song boundaries only** zachowuje jego absolutny TC. Oba tryby zachowują zakres źródła. Informacja LTC WAV nadal opisuje pierwotny plik.

**Use this timing behavior by default** zapamiętuje wybrany tryb dla kolejnych edycji. Zakres musi mieć dodatnią długość i mieścić się w jednej dobie timecode. Zmiana nie rozciąga ujęć proporcjonalnie ani nie przelicza ich względem nowego BPM. Song checks pokazuje zawartość poza utworem i nakładające się zakresy piosenek; sprawdź też Project check.

### Opis i etykieta kolorystyczna utworu
W **Setlist manager** wpisz **Song description** i wybierz **Song color label**, potem **Save song**. Opis obsługuje akapity i maksymalnie 10000 znaków. Etykiety: brak koloru oraz czerwony, pomarańczowy, żółty, zielony, turkusowy, niebieski, fioletowy i różowy. Dane są zapisywane z utworem w `.kosaedit`, kopiowane przy duplikowaniu i przywracane przez Undo.

Kolorowa kropka identyfikuje utwór w setliście, a Whole setlist pokazuje kolor w nagłówku i podkreśleniu. To wizualny podział segmentów; nie tworzy przerw ani nie zmienia TC. Podpowiedź nagłówka utworu na timeline zawiera opis. Bieżący opis jest widoczny w Operator, Director i na tablecie, jeśli włączona jest ich sekcja utworu oraz **Show song descriptions**. Ustawienia projektu pozwalają ukryć opis dla danego widoku niezależnie.

### Dwuklik przenosi do początku
**Go to song** lub **dwuklik utworu w obu widokach setlisty** wybiera go i przenosi wskaźnik do jego początku. Podczas odtwarzania z zegara wewnętrznego odtwarzanie trwa dalej z bieżącą szybkością J/K/L. Follow LTC/holdover, REC przełączeń i oczekująca operacja pliku blokują ręczną nawigację.

[image:docs/assets/v0.9.5/setlist-780-pl.png|Setlist manager: opis, kolor i osobne nagranie utworu. Przewiń formularz, aby przejść do czasu. Prywatny projekt testowy.|340]

### Dodawanie, kopia, usuwanie i kolejność
Add song tworzy utwór po ostatnim używanym adresie. Duplicate song kopiuje ujęcia, markery i linki mediów do nowego utworu z nowymi identyfikatorami; jego start znajduje się za końcem setlisty. Media źródłowe pozostają wspólnymi linkami. Delete song pyta przed usunięciem utworu i jego danych; pliki obrazu i dźwięku pozostają na dysku.

Przeciągnij utwór przed inny w Setlist lub Setlist manager. Dolny cel przenosi go na koniec; przyciski strzałek przesuwają o jedną pozycję. Zmienia się wyłącznie kolejność, bez zmiany timecode. **Arrange songs** jawnie układa utwory w tej kolejności od First song start timecode, z podanym Gap between songs; razem przesuwa całą ich zawartość. Każda operacja ma Undo. Blokada edycji przy ARM nadal obowiązuje; zapis próby REC należy zakończyć przed przebudową setlisty.

### Wszystkie utwory na jednej osi
**Whole setlist** układa utwory poziomo, jeden po drugim w kolejności setlisty, na wspólnych ścieżkach kamer lub wyjść. Odstępy między absolutnymi adresami TC nie tworzą pustych miejsc na ekranie. Każdy utwór ma własny nagłówek i linijkę z rzeczywistym timecodem. Kliknięcie, scrub i edycja odnoszą się do jego absolutnego TC; projekt nie jest przesuwany ani przeliczany przez ten widok.

Dla powtarzanego LTC wybierz utwór ręcznie i wyłącz Auto scene. **Follow** płynnie podąża za głowicą; ręczne przewijanie chwilowo wstrzymuje podążanie. Odświeżanie/interpolacja widoku 60 Hz poprawia czytelność, lecz nie zmienia momentu komend do miksera ani dokładności sprzętowej.


**Waveforms** pokazuje nagrania wszystkich utworów w Whole setlist, także niezaznaczonych. Odczyt działa w tle ze wspólnym ograniczonym cache i ponownie wykorzystuje wyniki dla tego samego pliku. Waveform używa zapisanego In/Out i położenia, przycinając je do utworu; źródłowe WAV-y LTC są wykluczone. To podgląd graficzny, nie kolejny odtwarzacz. Zmiana projektu anuluje nieaktualne odczyty.

### Dodawanie utworów z plików WAV zawierających LTC
**File > Import songs from LTC WAV…** albo ten sam przycisk w **Setlist manager** tworzy pozycje setlisty z nagranego LTC. Import obsługuje do **128 plików naraz**. Obsługiwane pliki czasu to PCM lub zmiennoprzecinkowe `.wav` w kontenerze RIFF/RF64, z 1-64 kanałami i częstotliwością próbkowania 8-384 kHz. W tych WAV-ach timecode jest sygnałem w próbkach audio. Import nie opiera się na metadanych BWF/iXML i nie wymaga odsłuchu przez kartę dźwiękową.

1. Potwierdź **Project frame rate**; w razie potrzeby najpierw zmień format projektu. W **LTC channel** wybierz **Auto-detect** albo konkretny kanał.
2. Naciśnij **Choose WAV files…** i wskaż pliki. Nazwa bez rozszerzenia staje się proponowaną **Song name / Nazwą utworu**; dekodowanie uruchamia się automatycznie.
3. Poczekaj na postęp w tle albo użyj **Cancel analysis**. Po zakończeniu całej analizy poprawnie odczytane pliki są wyświetlane od najwcześniejszego do najpóźniejszego odczytanego LTC. Równe odczyty zachowują kolejność wyboru plików; błędne wiersze pozostają widoczne. Lista nie przeskakuje podczas analizy. Po zmianie kanału wybierz **Analyze again**, ponieważ wcześniejszy wynik jest unieważniony. Cancel lub Close zamyka import bez dodawania utworów.
4. Sprawdź TC, sekundy całego pliku, kanał, próbkowanie i liczbę odczytanych klatek. W razie potrzeby zmień **Song name** (niepusta, do 200 znaków), **Start timecode** i **Duration · frames**. Liczbę klatek wpisz bez separatorów. Rozwiąż błąd pliku albo jawnie usuń jego wiersz koszem.
5. Naciśnij **Import songs**. Poprawna pozostała paczka jest dopisywana rosnąco według **końcowego Start timecode**, także po Twoich ręcznych zmianach, jako **jeden krok Undo**. Dotychczasowa kolejność setlisty, czas istniejących utworów, przypisania i ujęcia pozostają bez zmian; nowe piosenki nie mają jeszcze ujęć. Najpierw rozwiąż nakładanie zakresów.
6. Zapisz **Cmd+S**. Później zmień nazwę lub czas w **Setlist manager**.

Pierwsza poprawnie odczytana klatka ma określoną pozycję próbkową w WAV-ie. Ta pozycja pozwala wyliczyć TC początku pliku, także gdy przed uzyskaniem odczytu występuje wstęp audio. Opóźnienie samego dekodera nie jest dodawane do początku utworu. Długość pochodzi z całego pliku i jest przeliczana na siatkę klatek projektu. Przed realizacją porównaj odczytany adres z generatorem.

[note:LTC określa czas, nie jest dźwiękiem próby|Importowany WAV zapisuje się jako informacja o źródle LTC utworu, niezależna od nagrania audio. Nie trafia do odtwarzacza referencyjnego i nie jest odtwarzany przez import. Muzykę albo nagranie próby dodaj osobno, zgodnie z rozdziałem 11.]

[diagram:ltcSongs|Dwie niezależne role plików: LTC ustala czas utworu, a nagranie muzyki służy do opcjonalnego odsłuchu. Żaden import nie uruchamia Follow LTC ani ARM.]

### Import wymaga poprawnej całej paczki
Przed zatwierdzeniem rozwiąż zgłoszone błędy: brak pliku lub możliwości odczytu, niepełny albo nadal zmieniany plik, brak zgodnego LTC, niejednoznaczny kanał, nieciągły kod, nakładanie na istniejącą setlistę lub wewnątrz paczki oraz przekroczenie końca doby timecode. Dekoder wymaga co najmniej trzech kolejnych poprawnych klatek. Automat odrzuca kilka kanałów z prawidłowym LTC, także z powielonym sygnałem: wybierz kanał jawnie. Skok, powtórzona klatka i przerwa wewnątrz nagrania są odrzucane; sygnał musi trwać do końca nagrania. Aplikacja nie dodaje po cichu tylko poprawnej części paczki i nie przesuwa wcześniejszych utworów, aby zrobić miejsce.

Podgląd dotyczy projektu i fps użytych do skanowania. Wczytanie innego projektu, zmiana fps albo utrata zgody na edycję unieważnia import: otwórz go ponownie lub powtórz skanowanie dla bieżącego projektu. Zakresy istniejących piosenek są ponownie sprawdzane przy zatwierdzeniu; inna edycja czasu może spowodować nową kolizję wymagającą rozwiązania. Zakończ REC przełączeń przed przebudową setlisty. Obowiązują blokada przy ARM i hasło projektu. Anulowanie skanowania lub błąd walidacji zachowuje setlistę i historię Undo.

Przykład: wybierz pliki o odczytanych początkach 01:30:00:00, 01:10:00:00 i 01:20:00:00. Gotowy podgląd pokaże 01:10, 01:20, 01:30. Jeśli przed zatwierdzeniem zmienisz 01:30 na 01:05, nowa paczka zostanie dopisana jako 01:05, 01:10, 01:20. Ręczna kolejność wcześniejszych piosenek nie jest sortowana. Zmiana proponowanego początku zmienia położenie, a nie zapis pierwotnego LTC. Równe końcowe początki nadal powodują błąd kolizji; sortowanie nie zezwala na nakładanie utworów.

Projekt zapisuje ścieżkę WAV-a oraz pierwotne informacje o odczytanym czasie, bez osadzania audio. Ręczna zmiana proponowanego początku/długości ustawia granice nowego utworu, zachowując pierwotną informację o źródle LTC. Późniejsze przeniesienie lub usunięcie pliku nie kasuje już zatwierdzonych granic utworu. Zachowaj źródłowe pliki LTC z materiałami realizacji, aby móc sprawdzić pochodzenie timecodu.

## 9. LTC, zegar realizacji i polityki
### Odczyt sygnału i synchronizacja zegara
W panelu **LTC input** lub Settings wybierz kartę i kanał wejściowy: SSL 2+, Focusrite 2i2 albo inne wejście macOS. Aplikacja nie zmienia domyślnego urządzenia audio systemu. Podłącz generator do wejścia liniowego i ustaw zgodny format projektu.

**Enable monitor** uruchamia sam odczyt oraz prośbę macOS o dostęp do mikrofonu. Po wczytaniu projektu monitor może wrócić na zapisane wejście, jeśli urządzenie jest dostępne i aplikacja ma już zgodę. Received LTC pokazuje przyjmowany kod także bez włączenia synchronizacji. Monitor nie przesuwa zegara realizacji i nie uzbraja automatyki. Brak zapisanego urządzenia wymaga świadomego wyboru nowego wejścia.

**Follow LTC** przełącza zegar na wejście LTC i rozbraja automatykę; sprawdź pozycję, potem użyj ARM. **Stop following LTC** kończy synchronizację i rozbraja, ale zachowuje odczyt sygnału. **Stop monitor** zatrzymuje samo wejście. Przed zmianą karty lub kanału zatrzymaj synchronizację; monitor uruchomi się ponownie na nowym wejściu. Refresh devices odświeża listę kart.

[image:docs/assets/v0.9.6/ltc-pl-active-680x120.png|LTC input w szerokim dolnym panelu: kod/status po lewej, kompaktowe kontrolki po prawej. Natywny prywatny fixture, bez otwierania wejścia sprzętowego.|110]

### Pewniejszy start Follow na interfejsach USB
Sprawdź wejście/kanał, nadaj dostęp do mikrofonu i potwierdź **Received LTC**. Naciśnij **Follow LTC** lub **LTC LOCK** raz. Gdy zweryfikowany monitor już odbiera ten sam format i kanał, program wykorzystuje istniejące wejście oraz ostatni odczytany adres zamiast ponownie otwierać kartę. Uruchomienie urządzenia działa poza wątkiem interfejsu. Niegroźne powiadomienia USB nie resetują poprawnego wejścia; odłączenie lub rzeczywista zmiana kanałów/częstotliwości nadal jest zgłaszana.

Po podłączeniu Scarlett Solo/2i2 4th generation odśwież urządzenia i wybierz rzeczywisty kanał LTC. Waiting for LTC oznacza włączenie follow bez poprawnego kodu; wielokrotne naciskanie naprzemiennie wyłącza i włącza ten tryb. Najpierw sprawdź sygnał, fps/DF, kanał oraz uprawnienia. Zmiana dotyczy zgłoszonego wyścigu podczas startu; odbiór na fizycznej Scarlett pozostaje do przeprowadzenia.

### LTC LOCK obok ARM
Przycisk **LTC LOCK** w głównym pasku steruje tym samym trybem Follow LTC co panel wejścia. **ON / WŁ.** ma zamkniętą kłódkę i zielone tło; **OFF / WYŁ.** ma otwartą kłódkę i ciemne tło z obramowaniem. Wskaźnik pokazuje włączenie synchronizacji, a nie jakość sygnału. Pozostaje ON podczas oczekiwania na pierwszy poprawny kod albo Internal holdover. Podpowiedź przycisku pokazuje również szczegółowy status LTC. Przed ARM sprawdź **Received LTC** oraz status wejścia.

Włączenie przywraca 1x, rozbraja automatykę i oczekuje na pierwszy zaakceptowany kod z wybranej karty/kanału. Wyłączenie pauzuje zegar i rozbraja, zachowując monitor wejścia oraz przyjmowany timecode. Przy braku wejścia audio start LTC LOCK jest niedostępny; zatrzymanie aktywnej synchronizacji pozostaje dostępne. J/K/L, strzałki i Q/W zachowują dotychczasowe ograniczenia Follow LTC/holdover. Sam monitor wejścia nie blokuje tych funkcji.

[image:docs/assets/v0.9.4/transport-ltc-pl.png|Główny pasek w projekcie testowym: zielony LTC LOCK WŁ. przy rozbrojonej automatyce (UZBRÓJ). Wskaźnik pokazuje włączenie synchronizacji; przyjmowany sygnał potwierdź osobno w LTC input.|100]

Formaty projektu: 24, 25, 29.97 NDF, 29.97 DF i 30 fps. DF zmienia numerację, nie czas trwania klatki. Zmiana formatu zatrzymuje synchronizację i automatykę oraz przelicza pozycje z zachowaniem czasu rzeczywistego. Timecode pliku wideo jest osobną informacją; nie zastępuje wejścia LTC.

### Status i utrata sygnału
| Stan | Znaczenie i działanie |
| --- | --- |
| Monitoring / LTC received | Sam odczyt: kod jest wyświetlany, a zegar realizacji pozostaje niezależny. |
| Waiting for LTC | Wejście działa, ale nie ma zaakceptowanego kodu. Sprawdź kanał, poziom i fps. |
| LTC locked | Zegar korzysta z odebranego LTC. Samo wykrycie nie uzbraja automatyki. |
| Internal holdover | Po timeout zegar kontynuuje wewnętrznie. Limit 0 oznacza brak ograniczenia. |
| Relock pending | Powrót wymaga decyzji operatora zgodnie z polityką. |
| Holdover expired | Osiągnięto limit kontynuacji. Sprawdź sytuację i wznów świadomie. |

### Ustawienia zachowania
Manual switch: Pause automation, Resume at next cue lub Follow timeline. Seek: Require operator albo Chase timeline. Relock: Require operator, Return to LTC albo Keep internal clock. Gap: Hold current source albo BLACK. Reconnect oraz możliwość edycji przy uzbrojeniu ustawiasz osobno.

**ARM** jawnie uzbraja automatykę po walidacji projektu. **DISARM** zatrzymuje przyszłe komendy automatyczne. **RESUME** stosuje stan bieżącej pozycji. Dodatni Dispatch offset wysyła wcześniej; kalibruj go na nagranym fizycznym Programie i LTC, osobno dla danego toru.



## 10. Sterowanie mikserem i zapis przełączeń
### Praca na wyjściach wirtualnych
W trybie **Rehearsal outputs** polecenia zmieniają wirtualny stan miksera. Możesz ćwiczyć ARM, ręczne przejęcia, skoki i setlistę bez sterowania fizycznymi wyjściami. Kamera wybrana w Inspector, aktywny blok i faktyczny Program to różne informacje; sprawdzaj osobny panel Switcher status.

### Zapis próby
1. Przygotuj utwór i pozycję. Uruchom **REC** oraz zegar wewnętrzny lub poprawny LTC. W Output control wybierz Record changes dla Program, Preview i AUX. Każda wybrana trasa ma osobny zapis.
2. Wybieraj kamery z KosaEdit albo z fizycznego panelu ATEM. Zmiana źródła kończy poprzedni zapisany fragment i zaczyna następny.
3. Zatrzymaj REC, aby domknąć ostatni blok. Ręczne powroty CAM 1 > CAM 2 > CAM 1 powinny dać trzy fragmenty.
4. Obejrzyj wynik. Powtórne nagranie zakresu zastępuje wcześniejsze bloki tej samej trasy, przycinając lub dzieląc je. Inne trasy pozostają. Undo cofa zmianę; Save zapisuje zaakceptowaną próbę.

REC zapisuje cięcia i ich czas, nie plik obrazu z capture. Ujęcia dostają roboczy tytuł i notatkę; uzupełnij opisy dla operatorów. Odbiór ręcznych zmian z fizycznego panelu wymaga testu na danym mikserze.

### Automatyczne dodawanie SuperSource i innych nagrywanych wejść
**REC przełączeń automatycznie dodaje brakującą kamerę projektu**, gdy zapisuje prawidłowe wejście miksera zgłoszone przez podłączone SDK. Dotyczy to SuperSource 1/2, odtwarzaczy multimedialnych, generatorów kolorów, Color Bars, BLACK (fizyczne input ID 0), źródeł M/E/wewnętrznych i wejść fizycznych dostępnych w danym modelu. Numer kamery jest nową etykietą projektu; zachowane jest rzeczywiste input ID miksera. Nie trzeba wpisywać numerów SuperSource właściwych dla modelu.

1. Połącz mikser i sprawdź jego wejścia oraz rzeczywiste kafelki wyjść. Przygotuj utwór obejmujący timecode nagrania.
2. W **Output control > Record changes** wybierz obserwowane Program, Preview i/lub AUX. Wybór nagrywania jest niezależny od zgody na sterowanie.
3. Uruchom REC i podczas utworu wybierz SuperSource na obserwowanym wyjściu miksera. Przełącz na inne źródło lub naciśnij Stop REC, aby domknąć odcinek.
4. **Zakończony odcinek** tworzy blok ujęcia, a jeśli żaden wpis projektu nie mapuje tego input ID, również nową kamerę nazwaną według miksera. Sprawdź ją w Cameras i na timeline, następnie Save.

Kamera pojawia się po domknięciu odcinka przecinającego utwór, **nie od razu przy starcie REC**. Przykład: przy 40 zmapowanych kamerach fizycznych nagranie SuperSource dodaje pierwszy wolny dodatni numer projektu, np. CAM 41, i prawidłowo przypisane ujęcie. Kolejne użycie tego samego wejścia na Program, Preview lub AUX korzysta z tej kamery. Automatyczne dodawanie nie ma limitu liczby 40 kamer; ręczne Add camera zachowuje limit 40. Istniejące mapowanie zachowuje nazwę kamery i własny domyślny tytuł REC.

Używana jest prawidłowa długa nazwa miksera, ograniczona do 256 znaków i 4096 bajtów UTF-8. Gdy jej brakuje lub jest nieprawidłowa, aplikacja próbuje nazwy krótkiej, potem **Input <input ID>**. Kamerę można później normalnie nazwać, ustawić jej domyślny tytuł nagrania i przypisać listy nazw/opisów. Nowy domyślny tytuł jest początkowo pusty, więc nagrane ujęcie korzysta z nazwy kamery. Tożsamość wejścia jest przenoszona razem z odcinkiem; opóźnione odświeżenie interfejsu lub końcowe domknięcie nie wymaga zgadywania źródła na podstawie nowszego stanu.

Kamera i jej ujęcie stanowią jeden Undo i są zachowywane przez Save/odzyskiwanie w dotychczasowym formacie `.kosaedit`. Nie są hurtowo importowane wejścia nieużyte w poprawnym odcinku. Pusty/nieprawidłowy zakres, materiał poza utworami, blokada projektu, zastąpienie dokumentu i nieznane wejście bez prawidłowego opisu SDK nie tworzą osieroconej kamery. Nieznane źródło trafia do diagnostyki. Dodawanie nie zmienia nazw wejść, ustawień SuperSource ani routingu miksera.

**Nagranie SuperSource zapisuje wybór jego złożonego wyjścia.** Nie zapisuje osobnych pól obrazu, parametrów keyera ani ich animacji. Dostępność i routing wejść zależą od modelu miksera. Przed odtwarzaniem automatyki sprawdź ukończone bloki i mapowania oraz wykonaj próbę na sprzęcie.

Dotychczasowy **moduł Companion 0.4.1 / API 0.7 / Feedback 1** również widzi dodane źródła. Automatyczne presety Program obejmują tylko pierwszych 40 źródeł projektu; dla wyższego ID kamery, np. 41, ręcznie ustaw Route camera i właściwy feedback wyjścia. Pełną procedurę opisuje osobna instrukcja Companion.

[diagram:recordedSources|Wejście zgłoszone przez mikser staje się kamerą projektu wraz z poprawnym, domkniętym odcinkiem. Powtórzenia współdzielą mapowanie; SuperSource oznacza złożony obraz.]

### Status REC w głównym pasku
**REC ON / NAGR. WŁ.** ma czerwone tło, a **REC OFF / NAGR. WYŁ.** ciemne z obramowaniem. Wskaźnik dotyczy zapisu wybranych przełączeń jako ujęć timeline, niezależnie od nagrania MOV w Capture. **Pending / Oczekiwanie** z ikoną zegara z okrężną strzałką oznacza, że wewnętrzny silnik zapisu nie potwierdził jeszcze najnowszego polecenia. Przy starcie tło zostaje ciemne do potwierdzenia; przy zatrzymaniu czerwone do potwierdzenia. Opóźniony status sprzed polecenia nie może nadpisać jego zaakceptowanego wyniku. Przycisk działa także podczas Oczekiwania: kolejne kliknięcie odwraca żądany stan, a wskaźnik czeka na najnowsze potwierdzenie.

REC przełączeń wymaga co najmniej jednego utworu; pusty projekt pokazuje **Add a song before recording switcher changes**. Osobne audio nadal może nagrywać i tworzyć piosenki według TC. Start REC przełączeń rozbraja automatykę i przywraca 1x. Wymaga wybrania co najmniej jednej trasy **Record changes** i odblokowania projektu. Jeśli nie działa odtwarzanie wewnętrzne ani Follow LTC, REC uruchamia również zegar wewnętrzny. Stop domyka końcowe odcinki bez zatrzymywania działającego zegara realizacji. Potwierdź rzeczywiste kafelki Program/Preview/AUX i po próbie sprawdź bloki: REC ON potwierdza lokalny zapis, a nie pomiar klatki fizycznego przełączenia.

[image:docs/assets/v0.9.4/transport-rec-pl.png|Potwierdzony zapis przełączeń NAGR. WŁ. na czerwonym tle, przy LTC LOCK WYŁ. Powstają ujęcia timeline; nagranie MOV z Capture ma osobny status.|100]

### Przejście do sprzętu
W Preferences > Switcher wpisz IP/hostname, użyj Connect i sprawdź model, wejścia, M/E oraz AUX. Połączenie przechodzi w tryb sprzętowy i rozbraja automatykę. Sprawdź mapowanie każdego źródła, format generatora, trasy oraz Project check przed ARM. Ręczny CUT i wywołanie makra mogą działać niezależnie od uzbrojenia automatyki.

Panel **Switcher status** pokazuje tryb próby, łączenie, połączenie lub rozłączenie, nazwę miksera, host oraz aktualny Program/Preview/AUX. Używaj go do potwierdzania wyniku, nie samego podświetlenia bloku.

### Kafelki i status połączenia
Przy szerokości **od 366 pkt** panel **Switcher status** ma sterowanie/diagnostykę w lewej kolumnie, a **kafelki Program, Preview i AUX obok** w prawej; obie kolumny przewijają się pionowo. Poniżej 366 pkt sterowanie jest nad siatką wyjść we wspólnym pionowym przewijaniu, bez poziomego obcinania. Poszerzenie lub wydzielenie panelu przywraca dwie kolumny.

Wszystkie kafelki Program, Preview i AUX mają **84 pkt wysokości**, niezależnie od nazwy, REC i przejścia. Nazwa mieści się w dwóch wierszach; pełną odczytasz w podpowiedzi po zatrzymaniu kursora. Wiersz ikon ma zarezerwowane miejsce, więc włączanie statusu nie zmienia wysokości kafelka.

Switcher status pokazuje aktualne źródło na każdym wyjściu: czerwone kafelki Program, zielone Preview, niebieskie AUX. Ikona oka oznacza sam podgląd, otwarta kłódka - zgodę na sterowanie. Filtr ogranicza kafelki do wybranego typu. Stan po rozłączeniu jest przygaszony. Panel pokazuje host, model, liczbę wejść, M/E, AUX i makr, format wideo, wiek ostatniego odczytu i ostatni błąd. Refresh outputs odświeża stan; Connect i Disconnect zarządzają sesją.

### Zgoda na sterowanie i wybór zapisu próby
Otwórz Output control. Control udostępnia konkretną trasę aplikacji; Record changes niezależnie wybiera trasy do REC. Podgląd obejmuje także wyjścia, którymi aplikacja nie zarządza. W nowym i starszym projekcie domyślnie udostępniony jest Program oraz Preview M/E 1; inne M/E i wszystkie AUX wymagają jawnego wyboru. REC domyślnie monitoruje Program M/E 1. Ustawienia są zapisywane w projekcie.

Zmiana zgód rozbraja automatykę i unieważnia oczekujące komendy. Połączenie nie przebudowuje routingu miksera. Ręczne wybory, timeline, HTTP, OSC i MIDI respektują zgody. AUTO wymaga Program oraz Preview danego M/E, ponieważ ustawia i zamienia Preview. CUT na Program nie wymaga zgody na Preview. Allow macro commands jest domyślnie wyłączone: makro może zmienić dowolne ustawienie, także na nieudostępnionym wyjściu.

REC tworzy niezależne bloki dla obserwowanych tras i przy zatrzymaniu domyka każdy blok. Tytuł nowego bloku pochodzi z domyślnej nazwy ujęcia danej kamery albo, przy pustym ustawieniu, z jej aktualnej nazwy. Ustawianie tych tytułów opisuje rozdział 4. Podczas utraty połączenia nie tworzy ujęć opisujących nieznany stan. Zmiana listy nagrywanych tras domyka stare zakresy. Podczas REC zdarzenia SDK Program/Preview/AUX korzystają z czasu odbioru na Macu; odczyt co około 40 ms pozostaje zabezpieczeniem. Przepełnienie jest zgłaszane. Dokładność czasową potwierdź na sprzęcie.

### Liczba wyjść wirtualnych i filtr kafelków
W Ustawienia > Mikser > **Konfiguracja wirtualnego miksera** wybierz **1-4 M/E** oraz **0-64 AUX**, domyślnie 4 i 8. Każde M/E ma oddzielny Program i Preview. Liczby dotyczą stanu próbnego, komend ręcznych, dostępności tras i zapisu przełączeń. Konfiguracja fizycznego ATEM jest odczytywana z miksera i nie jest nadpisywana tymi kontrolkami.

Przed zmianą rozbrój automatykę i zakończ REC. Istniejące wyjścia zachowują źródła, nowe zaczynają od BLACK. Usunięte wyjścia używane przez ujęcia lub uprawnienia pozostają w projekcie, ale niedostępne trasy nie wykonują komend ani zapisu. Nowy projekt ma routing BLACK; zmiana nazw odświeża etykiety bez przełączania wyjść.

**Widoczne wyjścia** w statusie albo Ustawienia > Mikser > Wyjścia widoczne w statusie wybierają kafelki Program/Preview/AUX osobno. Pokaż wszystkie wyjścia obejmuje również nowe dostępne wyjścia; Ukryj wszystkie zachowuje pusty wybór. Filtr obrazu jest niezależny od zgody **Control / Sterowanie** i wyboru **Record changes / Zapis zmian**. Ukrycie kafelka upraszcza ekran, a nie odbiera zgody na automatykę.


[diagram:routes|Ta sama kamera może działać równocześnie na różnych wyjściach. Bloki na tej samej trasie nie mogą się nakładać.]

[image:docs/assets/v0.9.6/switcher-equal-tiles-pl-900.png|Kafelki Program, Preview i AUX mają wspólną wysokość 84 pkt i zarezerwowany wiersz REC/przejścia. Natywny fixture wyjść, bez połączenia z fizycznym mikserem.|320]

## 11. Wideo referencyjne, dźwięk i Sony MXF
### Plik wideo i fragment utworu
Wybierz utwór, otwórz panel Reference media i wybierz **Import video** z jego menu. Plik jest linkowany; aplikacja go nie kopiuje. Zostaw go w dostępnej lokalizacji. Jednemu utworowi przypisujesz jeden fragment pliku wideo, a ten sam plik możesz wykorzystać w wielu utworach.

| Pole | Co określa |
| --- | --- |
| Source In / Out · seconds | Początek i koniec wewnątrz pliku, w sekundach. Out musi być późniejsze niż In. |
| Place at timecode | Absolutny timecode projektu, w którym zaczyna się wybrany fragment. |
| Place at playhead | Przygotowuje pozycję zgodną ze znacznikiem; Apply zatwierdza. |
| File end | Wstawia odczytany koniec pliku jako Out. |
| Apply video segment | Zapisuje aktualne In, Out i pozycję na osi czasu. |

Odtwarzanie reaguje na start, przewijanie i skoki zegara wewnętrznego, LTC lub holdover. Granicą jest zakres utworu i faktyczny koniec pliku. Poza fragmentem player zatrzymuje się i pokazuje Outside video segment. Ścieżka VIDEO pokazuje nazwę pliku i zakres źródła. Transport podglądu obsługują przyciski KosaEdit oraz J/K/L aktywnego timeline lub dużego okna wideo.

**Assign this file to song** kopiuje link i wybrany fragment do innego utworu, umieszczając go przy początku tego utworu. Przejdź do niego i dostosuj In/Out. **Relink video** wskazuje plik ponownie. **Remove video** usuwa przypisanie, bez usuwania pliku z dysku. Dźwięk referencyjny jest domyślnie wyciszony; **Unmute reference audio** włącza odsłuch.

### Dodanie muzyki lub nagrania próby do utworu
Przed użyciem **Attach audio recording…** wybierz utwór w **Setlist manager** lub **Reference media > Song audio recording**. Wskaż WAV albo inny plik audio odtwarzalny przez macOS. Zwykłe przypisanie domyślnie odtwarza plik od zera przy **timecodzie początku utworu**. Klip może potem mieć osobne położenie i In/Out, niezależne od wideo. Nagrania ukończone w KosaEdit mogą też zostać przypisane automatycznie według TC, jak opisano w rozdziale 13. Dodanie audio nie zmienia nazwy utworu, ujęć, markerów ani granic czasu. Nie tworzy drugiej piosenki.

1. Wybierz utwór w Setlist lub Setlist manager.
2. W kontrolkach audio dodaj plik z nagraną muzyką. Sprawdź pokazaną nazwę pliku oraz falę.
3. Wybierz źródło odsłuchu zgodnie z tabelą poniżej. Pozostaw wyciszenie do potwierdzenia właściwego nagrania i wyjścia.
4. Użyj **L** albo Play przy 1x; **K** zatrzymuje odtwarzanie. Scrub i seek wyrównują referencję do zegara realizacji. Zwykłe odtwarzanie naprzód zachowuje ciągłość opisaną dalej.
5. Zapisz **Cmd+S**. **Replace / relink audio…** zastępuje link po przeniesieniu lub zmianie pliku. **Remove song audio** usuwa przypisanie, zachowując plik na dysku.

Odtwarzanie jest ograniczone do zapisanego fragmentu audio, dostępnego pliku i granic utworu. Poza ich przecięciem jest cisza. Krótsze nagranie nie skraca piosenki, a dłuższe jej nie przedłuża. Czas realizacji zmieniaj świadomie w Setlist manager.

### Fragment audio i położenie na osi
W **Song audio recording** ustaw **Audio timeline start TC**, **Audio Source In (s)** i **Audio Source Out (s, optional)**. Początek to absolutny adres projektu; In/Out to sekundy w oryginalnym pliku. Puste Out używa końca pliku z ograniczeniem granicami utworu. **Apply audio placement** lub Enter sprawdza i zatwierdza wszystkie pola jako jeden Undo.

Przykład: plik zaczyna się pięć sekund przed utworem. Ustaw początek klipu na TC utworu i In = 5. Możesz też zachować wcześniejszy TC pliku i In = 0; odtwarzane jest przecięcie z zakresem piosenki. Out musi być późniejsze od In i mieścić się w znanej długości pliku. Edycja zachowuje długość utworu, wideo, ujęcia i oryginalny WAV. Błędne pola oraz stary kontekst dokumentu/klipu są odrzucane. Zapisz przyjęty zakres.

Starsze projekty tylko z audioPath zachowują plik od zera przy początku utworu. Obecne `.kosaedit` przechowuje opcjonalne audioClip z położeniem i zakresem. Kilka utworów może korzystać z jednego pliku z różnymi offsetami. Waveform oraz odsłuch używają tego samego przypisania.

### Wybór jednego źródła odsłuchu
**Listening source** zapisuje się osobno dla każdego utworu. Starszy projekt schematu 1 bez tego pola korzysta z Automatic, który teraz preferuje przypisane audio utworu. Jednoczesne przypisanie muzyki i wideo nie sumuje ich dźwięku. Obraz pozostaje dostępny, a tylko wybrane źródło dostarcza audio referencyjne.

| Wybór | Odsłuchiwany dźwięk |
| --- | --- |
| Automatic - song audio if attached | Przypisane audio utworu, a przy jego braku ścieżka dźwiękowa wideo. |
| Song audio recording | Wyłącznie plik nagrania przypisany do utworu. Jeśli go brakuje, dodaj lub wskaż go ponownie. |
| Reference video audio | Wyłącznie ścieżka dźwiękowa reference video w ustawionym zakresie źródła. |

[note:Sprawdź źródło odsłuchu|WAV z LTC użyty do utworzenia piosenki nie jest jej nagraniem muzycznym. Pozostaje poza wyborem źródeł odtwarzania. Do odsłuchu dodaj osobne nagranie muzyki, zamiast wybierać plik zawierający tylko sygnał czasu.]

[diagram:songAudio|Obraz i odsłuch są niezależne: wideo pozostaje widoczne, a dokładnie jedno źródło audio korzysta z wybranego wyjścia, wyciszenia i poziomu.]

Ścieżka zapisana jako źródło LTC tego utworu jest odrzucana jako przypisanie nagrania muzyki. Jeśli przypisane audio jest niedostępne, Automatic zachowuje to źródło i nie przechodzi po cichu na dźwięk wideo. Brak pliku lub jawnie wybrane źródło bez dostępnego audio wymaga reakcji na status referencji. Wskaż właściwe nagranie ponownie albo świadomie wybierz inne źródło. Projekt przechowuje ścieżki i wybór odsłuchu, bez kopiowania mediów. Zachowaj dostęp do plików na tym Macu lub przypisz je ponownie po przeniesieniu projektu.

Dodanie i usunięcie audio to zwykłe zmiany projektu: obowiązują blokady edycji, REC próby i kontrola aktualności utworu. Wczytanie innego projektu albo usunięcie/zmiana docelowego utworu podczas wyboru pliku nie przypisze wyniku do innej piosenki. Cancel zachowuje wcześniejsze przypisanie. Undo odtwarza poprzedni link i wybór źródła.

### Wyjście, wyciszenie i poziom
W panelu Reference media albo dużym oknie wideo wybierz **Audio output** dla odtwarzacza referencyjnego. **System default** korzysta z domyślnego wyjścia Maca; wybór konkretnego urządzenia kieruje tylko ten odtwarzacz. Nie zmienia domyślnego wyjścia macOS ani karty wejściowej LTC. **Refresh audio outputs** odświeża listę po podłączeniu interfejsu.

| Kontrolka lub komunikat | Znaczenie |
| --- | --- |
| Unmute reference audio | Włącza odsłuch przy odtwarzaniu naprzód. |
| Mute reference audio | Wycisza odsłuch; to ustawienie domyślne. |
| Volume | Głośność 0-100%; przy 0% odsłuch jest wyciszony. |
| Selected output unavailable | Zapisane wyjście jest niedostępne. Dźwięk pozostaje wyciszony do świadomego wyboru dostępnego urządzenia albo System default. |
| Reverse playback is muted | Odtwarzanie wstecz jest wyciszone niezależnie od ustawienia odsłuchu naprzód. |
| No audio track in playback media | Odtwarzany plik nie ma ścieżki audio; sprawdź oryginał i proxy. |

Projekt zachowuje wyjście, poziom i wyciszenie. Powrót z J do L przywraca ustawienie odsłuchu naprzód. Te kontrolki dotyczą materiału referencyjnego; zapis capture, dekoder LTC i mikser audio ATEM mają osobne ustawienia.

Podczas ciągłego natywnego odtwarzania odsłuch utrzymuje dokładnie wybraną szybkość, np. 1x. Sam drift nie zmienia tempa ani nie wywołuje cyklicznego seek. Buforowanie nie ponawia tego samego polecenia startu; ścieżki i przetwarzanie dźwięku są przygotowywane raz przy wczytaniu materiału. Start, zmiana kierunku, jawne przewinięcie i rzeczywisty skok TC nadal wyrównują pozycję. Powyżej 2x kodek bez szybkiego odtwarzania używa wyciszonego podglądu klatek: **Fast video preview is muted for this codec**. Timeline zachowuje wybraną szybkość do 8x; dostępność odsłuchu przy takim tempie zależy od kodeka.

Przy wielu ścieżkach audio odtwarzacz włącza wszystkie i sumuje z jednakowym udziałem: każda ma wzmocnienie **1/N**, gdzie N to liczba ścieżek. Zachowuje to zapas poziomu przy sumowaniu. Próbka Sony FX6 ma cztery mono 48 kHz. To wspólny odsłuch; osobny wybór kanałów i mikser ścieżek nie są jeszcze dostępne.

### Sprawdzenie odsłuchu przed próbą
1. Wybierz utwór i pozycję wewnątrz przypisanego fragmentu wideo.
2. Wybierz dostępne Audio output, użyj Unmute reference audio i ustaw Volume powyżej 0%.
3. Naciśnij L, aby odtwarzać naprzód przy 1x, i sprawdź wybrane wyjście. Wejście LTC oraz domyślne wyjście macOS pozostają niezależne.
4. Naciśnij J: dźwięk wstecz jest wyciszony. Wróć przez L i sprawdź powrót ustawień odsłuchu.
5. Jeśli stary proxy nie ma audio, a oryginał zawiera dźwięk, użyj Recreate playback proxy opisanego w rozdziale 11 i powtórz odsłuch. Zapisz zaakceptowane ustawienia przez Cmd+S.

### Stan podglądu
Kontrolki audio w Reference media i dużym podglądzie pokazują stan synchronizacji. Podczas ciągłego natywnego odtwarzania player utrzymuje wybrane tempo; różnica jego zegara nie jest automatycznie korygowana zmianami szybkości ani powtarzanymi seek. **Reference offset** pokazuje tę różnicę. Zegar realizacji, timeline i sterowanie mikserem działają niezależnie od odtwarzacza.

| Komunikat lub akcja | Znaczenie |
| --- | --- |
| Reference preview is buffering | Oczekiwanie na dane; odtwarzanie może się wznowić po ich otrzymaniu. |
| Reference offset · +N.N s | Różnica względem zegara. Dodatni offset oznacza opóźniony podgląd, ujemny wyprzedzenie. |
| Resync reference | Jawnie wyrównuje obraz i dźwięk referencyjny; nie przesuwa timeline ani nie steruje mikserem. |

### Gdy podgląd trwale odstaje
1. Sprawdź gotowość pliku, przypisany fragment i wybrane Audio output. Do odsłuchu naprzód użyj 1x, Unmute reference audio i Volume powyżej 0%.
2. Podczas buforowania pozwól odtwarzaczowi wznowić pracę. Zegar realizacji i wybór kamer działają dalej.
3. Przy trwałym przesunięciu użyj **Resync reference**. Wykonuje jawny skok samego materiału referencyjnego; zegar, ujęcia, ARM i mikser zachowują swój stan. Przycisk jest dostępny dla gotowego medium wewnątrz przypisanego fragmentu.
4. Po wyrównaniu odsłuchaj kilka minut przy 1x, a następnie sprawdź pauzę i ręczne przewinięcie. Powtórz osobno na używanych wyjściach, np. SSL 2+ oraz wyjściu MacBooka. Zanotuj urządzenie, plik, tempo i moment ewentualnej przerwy.

Jawne przewinięcie i rzeczywisty skok TC nadal wyrównują pozycję, a K pauzuje również przy oczekującym seek. Wstecz oraz szybki podgląd bez natywnego wsparcia kodeka pozostają wyciszone. Testy programowe synchronizacji i dekodowania nie potwierdzają odsłuchu fizycznego urządzenia.

Utwór bez reference video nie wyświetla komunikatu o braku wideo na timeline. Dla przypisanego klipu nadal pozostaje informacja o odtwarzaniu poza jego segmentem.

### Import i metadane
Import video przyjmuje także MXF. Panel Reference media pokazuje metadane kontenera i **File timecode** niezależnie od formatu projektu. Rozpoznanie MXF i jego TC nie oznacza, że macOS potrafi odtworzyć użyty kodek. Brak kodu albo niejednoznaczne metadane są zgłaszane; pozycję można ustawić ręcznie.

Sprawdzony plik Sony `961_0004.MXF` zawiera 50 fps NDF i początkowy TC **01:09:07:00**. AVFoundation nie odtwarzał tego konkretnego pliku. To wynik dla próbki, nie potwierdzenie wszystkich kodeków i trybów nagrywania FX6.

### Przypisanie według TC pliku
**Use file timecode** ustawia Place at timecode na podstawie kodu źródła oraz Source In. Zgodne rodziny zegara mogą mieć różne fps; adres jest przeliczany na najbliższą klatkę projektu z zachowaniem godzin, minut, sekund i części klatki. Przykład: 50 fps NDF 01:09:07:00 daje klatkę 103675 projektu 25 fps, a In = 2 s daje 103725.

Niezgodność rodziny czasu, np. 29.97 wobec 25 albo DF wobec NDF, wymaga ręcznej pozycji. Przy DF wymagany jest także zgodny klatkaż pliku i projektu. Dodatkowo fragment musi mieścić się w utworze. Samo odczytanie metadanych nie przesuwa timeline; jest to jawna decyzja przyciskiem.

### Proxy do odtwarzania
1. Jeśli plik nie odtwarza się natywnie, wybierz **Create playback proxy**.
2. Wskaż nowy plik `.mov` i dysk z wolnym miejscem. Aplikacja tworzy osobny obraz ProRes Proxy, wykorzystując FFmpeg dołączony do gotowego pakietu. Wszystkie ścieżki audio zachowuje osobno jako PCM 16-bit; cztery mono 48 kHz próbki FX6 pozostają czterema ścieżkami. Choose FFmpeg pozwala wskazać inną instalację, np. przy pracy z kodem źródłowym.
3. Poczekaj na zakończenie. Cancel proxy przerywa zadanie. Istniejący plik nie jest nadpisywany; oryginał pozostaje bez zmian.
4. Sprawdź obraz, dźwięk i granice segmentu. Odtwarzanie korzysta z proxy, zachowując Source In/Out w sekundach i pozycję projektu. Use original video usuwa przypisanie proxy, nie plik z dysku.

**Recreate playback proxy...** tworzy nowy plik, gdy poprzedni proxy nie zawiera audio albo wymaga ponownego utworzenia. Nie nadpisuje poprzedniego proxy ani oryginału. Po zakończeniu ponownie sprawdź odsłuch i pozycję obrazu.

**Link playback proxy** przypisuje gotowy plik proxy, który musi zaczynać się od początku oryginału, zachowywać jego początkowy TC i obejmować wybrany zakres Source In/Out.

Konwersja dotyczy całego pliku i może trwać długo. ProRes może zajmować dużo miejsca; przygotuj pojemność przed próbą. Projekt zachowuje linki do oryginału i proxy, ale nie pakuje tych plików. Utrzymuj obie lokalizacje dostępne.

### Menedżer mediów i przenośna kopia projektu
Otwórz **Preferences > Project media manager**. Każda ścieżka ma jeden wpis z rolami Video, Audio, Proxy, LTC lub Recorded audio, nazwami utworów i dostępnością. Relink i zbieranie obejmują też oczekujące przypisania nagranego audio oraz archiwum ostatniego nagrania, zachowując ich współrzędne. **Refresh** sprawdza pliki, a **Finder** pokazuje dostępne źródło.

Dla jednego źródła użyj **Relink…**. Po przeniesieniu katalogu wybierz **Find missing media in folder…**. Wyszukiwanie proponuje tylko jednoznaczne nazwy plików; powtórzone nazwy pozostawia nierozwiązane. Sprawdź **Review proposed relinks** i zatwierdź **Apply relinks** dopiero po upewnieniu się, że to te same nagrania. Nazwa pliku nie potwierdza długości, kodeka ani treści. Operacja zmienia ścieżkę we wszystkich korzystających z niej utworach razem, zachowuje Source In/Out i TC timeline oraz obsługuje Undo. Zmieniony dokument/rewizja unieważnia propozycję.

**Collect portable project…** tworzy nowy folder z **Project.kosaedit** i **Media/**. Wspólne nagranie koncertu jest kopiowane raz; wideo, audio, proxy i źródła LTC mają w kopii ścieżki względne. Przenoś cały folder, otwórz Project.kosaedit na drugim Macu i sprawdź urządzenia, narzędzia oraz uprawnienia wyjść. Otwarty oryginał i pliki źródłowe pozostają na miejscu. Istniejący katalog nie jest nadpisywany; brak/niedostępność źródła przerywa zbieranie z błędem. Przed przygotowaniem kopii zakończ nagrania i oczekujące przypisanie audio. Folder nie jest szyfrowany i zawiera konfigurację/tokeny projektu.


### Anulowanie mediów i postęp pracy
Inspekcja mediów ma **dwa równoległe zadania**, **cache 24 źródeł**, **limit całkowity 20 s** i **15 s dla inspekcji ffprobe**. To limity inspekcji; konwersja długiego wideo lub analiza dźwięku mają własny postęp i mogą trwać dłużej. Wspólne żądania używają tego samego zadania; anulowanie ostatniego odbiorcy zatrzymuje/usuwa nieaktualne oczekujące zadanie. Przekroczenie czasu lub anulowanie daje komunikat zamiast bezterminowego oczekiwania. Po poprawieniu pliku/urządzenia użyj Refresh lub ponów operację.

**Find missing media in folder…** i **Collect portable project…** mają jawny przycisk **Cancel**. Przy zbieraniu mediów widać ukończone/wszystkie pliki, skopiowane/wszystkie bajty i nazwę bieżącego pliku. Kopiowanie porcjami działa w tle. Przed startem sprawdzane jest dostępne miejsce, jeśli macOS raportuje je wiarygodnie; późniejsza zmiana miejsca lub zawartości źródła nadal może przerwać operację.

Docelowy folder staje się gotową całością dopiero po skopiowaniu wszystkiego i końcowym sprawdzeniu anulowania. Cancel lub błąd usuwa częściowy katalog roboczy i pozostawia istniejący cel. Otwarty projekt i oryginalne pliki pozostają na miejscu. Nie traktuj częściowej kopii roboczej jako dostawy: poczekaj na **Portable project ready** i przenoś kompletny opublikowany folder.

### Znalezienie utworu w długim wideo według dźwięku
Otwórz **Timeline > Match video by audio…**, przycisk dopasowania na górze **Reference media** albo dużego podglądu wideo lub **Preferences > Match video by audio**. Moduł porównuje nagranie muzyki z audio długiego wideo tego samego wykonania. Może pomóc przypisać właściwy fragment koncertu bez ręcznego przeszukiwania całego pliku. Nie korzysta z sygnału LTC jako muzycznej referencji i nie zakłada, że dwa niezależne nagrania brzmią identycznie.

1. Wybierz utwór i zakończ REC przełączeń. W Preferences sekcja **Audio reference matching** jest od razu rozwinięta. **Use selected song** pobiera bieżące pliki i początek źródłowego audio. Ikony folderów pozwalają wybrać **Reference audio** oraz **Long reference video**. Wybór innego audio służy analizie; nie zastępuje automatycznie przypisanego odsłuchu utworu.
2. **Audio In (s)** wskazuje początek próbki w pliku audio; przy istniejącym klipie musi należeć do jego In/Out. W **Analyse (s)** wybierz **4-90 s**, domyślnie 60 s. Wybierz charakterystyczną muzykę lub mowę, unikając samej ciszy i powtarzalnych odcinków.
3. Naciśnij **Analyse soundtracks**. Odczyt i porównanie działają w tle z paskiem postępu; **Cancel analysis** przerywa pracę. Analizowana jest pierwsza ścieżka audio wideo, maksymalnie sześć godzin. Niedekodowalny dźwięk lub materiał bez audio zgłasza błąd; w razie potrzeby działa konwersja samego audio przez dostępny FFmpeg.
4. Wybierz propozycję początku wideo. **Similarity** jest miarą podobieństwa, nie prawdopodobieństwem ani gwarancją. **Tentative · verify manually** oznacza wstępny wynik. Kilka podobnych refrenów może dać kilka propozycji; przy braku wiarygodnego wyniku wybierz dłuższy, inny fragment tego wykonania.
5. **Preview candidate** jest wymagane przed Apply. Otwiera osobny, początkowo wyciszony podgląd na wybranej pozycji. Użyj Play/Pause, suwaka pozycji, przewijania ±5 s i wyciszenia, aby sprawdzić obraz oraz synchronizację; nie przesuwa to wskaźnika projektu. Zmiana propozycji wymaga jej nowego podglądu.
6. Dopiero **Apply matched segment** przypisuje fragment wideo do utworu. Zmiana ma Undo i zapisuje się po **Cmd+S**. Zachowuje audio, timecode utworu, ujęcia i markery. Zmiana projektu, utworu, jego mediów lub blokady edycji unieważnia kontekst; ponów analizę przed zastosowaniem.

**Przykład:** referencja zaczyna się od 0 s audio, a do analizy wybierasz odcinek od 60 s. Jeżeli odpowiada mu 300 s wideo, początek przypisanego wideo wynosi 240 s. Odcinek wideo trafia na dotychczasowy TC audio, nie przesuwa piosenki. Koniec jest ograniczony zakresem audio/utworu oraz długością wideo. Jeśli dopasowanie wymagałoby początku przed plikiem wideo, ustaw późniejszą próbkę lub skoryguj segment ręcznie.

[diagram:audioMatch|Analiza daje propozycje. Wyciszony podgląd i jawne Apply oddzielają wyszukiwanie od zmiany przypisania.]

Krok analizy wynosi 32 ms. Opóźnienie mikrofonu, pogłos i dryf niezależnych zegarów mogą wymagać ręcznej korekty In/Out; wynik nie potwierdza dokładności jednej klatki. Pliki źródłowe nie są przycinane ani nadpisywane. Wyniki analizy są tymczasowe; projekt zachowuje zaakceptowane przypisanie wideo.

### Dopasowanie jednego koncertu do wielu utworów
W **Reference media** albo **Preferences > Match video by audio** wybierz **Match video to whole setlist…**. Okno **Match video to setlist** odczytuje długą ścieżkę koncertu jeden raz i porównuje wybrane utwory z tym wspólnym wynikiem. Każdy utwór musi mieć już plik audio do odsłuchu; brak audio i pochodzenie zawierające tylko LTC są pomijane. Narzędzie nie tworzy utworów ani nie przypisuje muzyki do odsłuchu.

1. Wybierz **Long reference video**. Opcjonalnie wskaż **Playback proxy…**: plik pełnej długości, zgodny czasowo z oryginałem, a nie wycinek z innym początkiem. Analizowana jest pierwsza ścieżka audio źródła odtwarzania.
2. Włącz **Include song** dla właściwych wierszy. Ustaw **Offset from song audio In (s)** i **Analyse (s)**, **4-90 s**, domyślnie 60 s. Przesunięcie liczy się od zapisanego In audio każdego klipu, więc sprawdź dostępną długość we wszystkich wybranych utworach. **Reload setlist** usuwa nieaktualne wyniki i wczytuje bieżące przypisania.
3. Naciśnij **Analyse selected songs**. Postęp obejmuje wspólny odczyt koncertu i kolejne porównania. **Cancel analysis** przerywa pracę bez zmiany przypisań w projekcie. Błąd jednego utworu pozostaje przy nim, a pozostałe mogą otrzymać propozycje.
4. Wybierz wiersz i propozycję. **Similarity** jest oceną podobieństwa, nie prawdopodobieństwem. **Preview candidate** jest obowiązkowe dla każdej pary utwór/propozycja; podgląd jest początkowo wyciszony i nie przestawia wskaźnika projektu. Zmiana propozycji zeruje jej sprawdzenie. Zweryfikuj obraz, frazę i ewentualną różnicę mikrofonu/zegara.
5. Sprawdzone wiersze udostępniają **Apply**. Pozostaw tylko utwory, które chcesz zmienić, i użyj **Apply reviewed selection**. Cała przyjęta grupa zapisuje się jako **jeden krok Undo**; Cmd+Z przywraca ją wspólnie. Zastosowane wiersze mają stan **Applied** i nie można ich ponownie zastosować z tych samych wyników.

[image:docs/assets/v0.12.0/batch-match-pl-1100.png|Zbiorcze dopasowanie: dwa utwory mają propozycje, a jeden zgłasza brak/nieodczytywalne audio. Preview candidate jest wymagane przed odblokowaniem Apply reviewed selection. Prywatne natywne okno PL z wygenerowanymi mediami.|340]

Zmieniają się tylko przypisania wideo zaakceptowanych utworów. TC/granice utworów, ujęcia, markery i audio do odsłuchu pozostają bez zmian; oryginały nie są przycinane ani nadpisywane. Wyliczenie uwzględnia pozycję analizowanego fragmentu wobec zapisanego In audio. Zakres jest ograniczony zawartością audio/utworu i długością wideo. Krok analizy 32 ms nie oznacza dokładności jednej klatki.

Przed zapisem ponownie sprawdzane są projekt/sesja dokumentu, czasy utworu, fps, dotychczasowe przypisania i tożsamość plików. Zmiana kontekstu, brak/zmiana pliku, REC miksera lub blokada edycji odrzuca całą zaznaczoną grupę. Przeanalizuj aktualny projekt zamiast stosować stare wyniki. Wyniki i sprawdzenie są chwilowe; zaakceptowany projekt zapisz przez **Cmd+S**.

[diagram:batchMatch|Jeden odczyt koncertu dostarcza propozycje utworów. Sprawdź każdą wybraną propozycję przed wspólnym Apply; TC i audio do odsłuchu pozostają bez zmian.]

### Wideo o rozmiarze okna
Wybierz **Workspace > Open large video preview**, przycisk w Reference media albo podwójnie kliknij mały podgląd. Osobne okno można przesunąć, powiększyć i przełączyć na pełny ekran. Używa tego samego odtwarzacza co mały podgląd, więc drugie okno nie uruchamia drugiego dekodera pliku.

Kliknij **obraz** w dużym podglądzie, aby używać **J/K/L** bez powrotu do timeline. Ramka i **Video keyboard active · J K L** potwierdzają fokus; wcześniej widoczna jest podpowiedź Click video to use J K L. Obowiązuje ta sama drabinka do 8x, zwalnianie przeciwnym klawiszem i pauza; własne klawisze wstecz/pauza/w przód z Keyboard shortcuts zastępują tu domyślne J/K/L. Ten widok nie przejmuje strzałek. Kontrolki, pola i inne okna zachowują własną klawiaturę; Follow LTC, holdover i REC przełączeń blokują transport, ale sam monitor LTC nie.

**Fill** wypełnia okno, przycinając brzegi; wyłączenie pokazuje cały kadr z zachowaniem proporcji. User preferences osobno włącza duży timecode oraz aktualną kamerę Program M/E 1 i następne ujęcie. Mute reference audio pozostaje dostępne. Transport steruje zegarem realizacji, a Outside video segment oznacza zatrzymanie poza przypisanym fragmentem.

## 12. Markery i widoki operatora/realizatora
### Edycja markerów
Otwórz **Timeline > Marker editor** albo przycisk edytora na pasku timeline. Podwójne kliknięcie markera także otwiera to okno. Wybierz utwór, a następnie marker z tabeli. Zmień nazwę i absolutny timecode, po czym wybierz Save marker. Czas musi mieścić się w zakresie utworu; obowiązuje blokada edycji przy ARM.

Add marker at playhead tworzy wpis przy bieżącej pozycji, ograniczonej do utworu. Go to marker wybiera właściwy utwór i przewija do markera. Delete marker usuwa wpis. Zapisane zmiany podlegają Undo i zapisowi projektu. Operatorzy dostają nowe nazwy i czasy bez osobnego eksportu.

### Okno operatora
**Operator** otwiera osobne okno, domyślnie dla **jednej wybranej kamery**. Duży timecode, nazwa kamery i operatora, opisy ujęć oraz Program/Preview/M/E/AUX pozwalają skupić się na stanowisku. W ustawieniach można zachować widok pełnej kolejki **Wszystkich nadchodzących kamer**. Skala tekstu i sekcje są konfigurowalne; bank wszystkich kamer jest pominięty, a status techniczny domyślnie ukryty. Etykiety wyjść pochodzą z odczytu miksera, natomiast karty pokazują plan. Plan i wynik mogą się różnić przy ręcznym przejęciu.

Widok zachowuje bieżący i następny marker, odliczanie oraz listę markerów utworu. Wybór kamery i skala tekstu są zapisywane z projektem. Możesz przenieść okno na drugi ekran.

### Okno realizatora
**Director** otwiera dodatkowe okno ze stanem bieżącego/następnego ujęcia i timeline. Wybierz Camera lanes albo Output lanes, Selected song albo Whole setlist, wysokość Compact/Standard/Large i zoom. Zmiany prezentacji realizatora nie zmieniają układu ani zoomu edytora. Full screen powiększa jego własne okno. To ten sam projekt i te same komendy ARM, nie oddzielna kopia realizacji.

### Operator na tablecie
Otwórz link tylko do podglądu utworzony w Preferences > Network control. Link przypisany do kamery pokazuje wyłącznie jej wskazówki i oczekujące alternatywy; link reżysera pozwala oglądać wszystkie kamery. Duży timecode, wyjścia, ujęcia i markery stosują projektowy układ operatora. Pola wyboru kamery i zakresu są zablokowane dla linku konkretnej kamery. Dopisanie `&control=1` do linku podglądu nie nadaje sterowania: serwer odrzuca takie polecenia kodem HTTP 403. Tylko token Companion lub włączony dawny token sterowania może pokazać i obsłużyć dodatkowe przyciski.

### Opis utworu na ekranach realizacji
**Show song descriptions** w ustawieniach Operator i Director włącza opis w sekcji bieżącego utworu. Wyłączenie nie ukrywa samej nazwy. Widok natywny i tablet korzystają z konfiguracji Operator; Director ma osobny wybór. Opis bieżącego utworu może przekazywać uwagi o wejściu zespołu, świetle lub specjalnym finale bez powtarzania ich w każdym ujęciu.

### Ustal informacje dla każdego operatora
Otwórz **Ustawienia > Widoki operatora i realizatora** i wybierz **Operator** albo **Director / Realizator**. Konfiguracja jest zapisywana z projektem, niezależnie od dokowania paneli i uprawnień sterowania wyjściami. Natywne okno operatora i strona na tablecie korzystają z tej samej kolejności sekcji, widoczności, pól i ustawień domyślnych.

| Ustawienie operatora | Wybór i zastosowanie |
| --- | --- |
| Instrukcje | **Selected camera / Wybrana kamera** pokazuje własne i alternatywne ujęcia kamery; **All upcoming cameras / Wszystkie nadchodzące kamery** zachowuje pełną kolejkę ujęć różnych kamer. |
| Rozmiar tekstu | 80-200%, domyślnie 100%. Dobierz do odległości od ekranu. |
| Liczba nadchodzących ujęć | 1-100, domyślnie 25. Więcej kart przydaje się podczas próby, mniej na małym monitorze. |
| Pola karty ujęcia | Niezależnie włącz nazwę, opis, wyjście, początek TC i odliczanie. |
| Widoczne sekcje i kolejność | Timecode, kamera, bieżący utwór, rzeczywiste wyjścia kamery, aktualne/nadchodzące ujęcia, markery i status techniczny. Włącz sekcję i przesuń strzałkami. |
| Presety | Operator kamery, Wszystkie kamery, Minimalny. Preset operatora nie zmienia ustawień realizatora. |

Status techniczny jest domyślnie ukryty, aby ekran zawierał potrzebne instrukcje. Nie ma ogólnego banku statusów wszystkich kamer. Jeśli realizacja potrzebuje danych technicznych, włącz sekcję jawnie. **Rzeczywiste wyjścia kamery** dotyczą tylko wybranej kamery i również mogą być ukryte. Ukryta sekcja zachowuje miejsce w kolejności do późniejszego przywrócenia.

### Pasek zbliżania się ujęcia
W **Preferences > Operator and director views > Operator > Cue card fields** włącz **Cue countdown progress bar**. **Progress look-ahead · seconds** ustawia zakres **1-120 s**, domyślnie **15 s**. Widoczność jest niezależna od liczbowego Countdown; oba ustawienia zapisują się z projektem i dotyczą natywnego operatora oraz tabletu.

Pasek przyszłego ujęcia napełnia się na zielono wraz ze zbliżaniem do jego początku. Przy zakresie 15 s: 15 s do ujęcia oznacza pusty pasek, 7,5 s połowę, a dojście do początku pełny. Aktywne ujęcie pokazuje pełny czerwony pasek; to sygnał NOW, nie odmierzanie pozostałej długości ujęcia. Pauza zatrzymuje odliczanie. Wstecz i zmiana szybkości odnoszą się do pozycji zegara realizacji. Po utracie łączności tablet przygasza stan i przerywa jego animowanie.

Zmieniaj zakres zależnie od pracy operatora, np. 5 s dla szybkich cięć albo 30 s dla przygotowania ruchu. Tryb **All upcoming cameras** nadal zachowuje całą kolejkę, a **Selected camera** własne instrukcje i alternatywy. Pasek nie jest feedbackiem fizycznego Program i nie przełącza miksera.

[image:docs/assets/v0.9.7/operator-cue-progress-pl.png|Operator z paskami przygotowania: pełny czerwony oznacza aktywne ujęcie, zielony zbliżanie do następnego. Prywatny natywny widok testowy, bez połączenia ze sprzętem.|360]

### Widok realizatora
Realizator ma własną kolejność sekcji: Timecode i utwór, kontrolki widoku timeline, aktualne ujęcie, następne ujęcie, timeline, status projektu i automatyki. Wybierz **Camera lanes / Tory kamer** albo **Output lanes / Tory wyjść**, jeden utwór lub całą setlistę oraz wysokość toru **36-120 pt**, domyślnie 62. Zoom i Follow są niezależne od edytora. **Timeline zoom** można też zmienić w Preferences > Operator and director views > Director; używa tej samej wartości co okno realizatora. Preset realizatora przywraca standard, a preset samego timeline ogranicza otaczające karty i statusy.

[diagram:monitor|Projekt przechowuje wspólną konfigurację prezentacji. Tablet korzysta z ustawień operatora, a realizator ma własną kolejność sekcji i układ timeline.]

### Przygotowanie ekranu instrukcji
Wybierz Wybrana kamera i właściwą kamerę, pozostaw Timecode, Kamerę, Ujęcia i Markery, ukryj status techniczny i zwiększ tekst. Do pełnej kolejki próby wybierz Wszystkie nadchodzące kamery i więcej kart. Sprawdź oba warianty na docelowym monitorze; równoległe wyjścia i kamery alternatywne mogą mieć kilka ważnych instrukcji jednocześnie.

W linku bez ograniczenia `camera=2` wybiera CAM 2. Link jednej kamery wymusza jej zakres mimo zmiany adresu i blokuje wybór kamery/zakresu. Język pozostaje lokalny, a projekt definiuje wspólny układ treści. Przy nieaktualnym połączeniu potwierdzone tally są czyszczone, zamiast pozostawiać ostatnie pozorne ON AIR.


[image:docs/assets/v0.9.5/operator-native-song-description-pl.png|Operator: opis utworu nad bieżącymi i następnymi instrukcjami wybranej kamery. Prywatny projekt testowy, bez fizycznego sprzętu.|300]

[image:docs/assets/v0.9.0/monitor-settings.png|Ustawienia widoków projektu: zakres, pola kart, widoczność i kolejność sekcji.]

[image:docs/assets/v0.9.0/operator-all-cameras.png|Natywny widok wszystkich nadchodzących kamer zachowuje pełną kolejkę różnych kamer.]

[image:docs/assets/v0.9.0/director.png|Widok realizatora pozwala wybrać tory kamer/wyjść i widoczne sekcje.]

## 13. Capture i nagrywanie obrazu/dźwięku
### Najpierw uruchom wejście capture
Ustawienia > Capture pokazują źródła **DeckLink / UltraStudio** oraz **AVFoundation**: kamerę Maca, Continuity Camera i urządzenia USB udostępnione przez macOS. Po podłączeniu odśwież listę. DeckLink wymaga Desktop Video oraz połączenia/formatu SDI lub HDMI; kamera wymaga zgody macOS. Samo wyszukanie urządzeń nie uruchamia kamery ani prośby o dostęp.

Wybór DeckLink korzysta z indeksu listy urządzeń. Po zmianie kolejności podłączenia sprawdź wyświetlaną nazwę i format wejścia przed startem. Kamery AVFoundation używają tożsamości urządzenia macOS.

DeckLink domyślnie nagrywa osadzony dźwięk stereo 48 kHz. Dla kamery/USB wybierz oddzielnie **Capture audio input / Wejście audio capture**; może być inne niż interfejs LTC. Nadaj dostęp do mikrofonu, jeśli nagrywasz wybrane wejście. Wyjście odsłuchu referencji i mikser audio ATEM mają osobne ustawienia.

**No audio · video only** w Recorded audio channels wyłącza ścieżkę audio świadomie, także dla DeckLink. Kamera/USB bez wybranego Capture audio input również może nagrywać sam obraz. W takim trybie przycisk nazywa się **Record video…**, a status pokazuje **Waiting for video / Recording video**. Wybrane lub osadzone audio w A/V pozostaje wymagane: jego brak nie przełącza nagrania po cichu na nieme.

Status diagnostyczny **Video only** potwierdza brak ścieżki audio. Aby nagrywać dźwięk, zmień Recorded audio channels z No audio · video only na właściwy układ; dla kamery/USB przypisz również Capture audio input.

Start nagrania wymaga działającego capture. Uruchamianie/zatrzymywanie capture, wybór pliku oraz aktywny lub finalizowany zapis blokują drugi Start. Stop pozostaje dostępny podczas zapisu; finalizacja blokuje powtórne Stop. Po zmianie projektu opóźnione okno zapisu lub callback poprzedniej sesji nie uruchamia nagrania w nowym dokumencie, także przy tym samym UUID projektu.

[image:docs/assets/v0.9.6/capture-pl-video-only-ready.png|Capture: działające wideo bez przypisanego audio umożliwia Record video. Kontrolki w prywatnym natywnym oknie testowym, bez uruchamiania kamery lub sprzętowego zapisu.|155]

### Nagranie odebranego LTC do WAV
Otwórz **Audio file recording** w LTC input albo Capture / recording. Uruchom monitor wejścia na właściwym urządzeniu i kanale. **Record received LTC…** pozwala wskazać nową ścieżkę `.wav`. Zapisuje rzeczywiste próbki odebrane z monitorowanego kanału; nie generuje ani nie odtwarza sygnału LTC. Nie wymaga LTC LOCK ani ARM.

Potwierdź **Waiting for audio samples**, potem **Recording audio**. Status pokazuje czas nagranych próbek, nazwę, kanały, częstotliwość, bajty. TC pozostaje zakodowany w nagranym sygnale; surowy plik nie ma kotwicy BWF. **Stop LTC recording** kończy plik niezależnie od REC przełączeń. Wyłączenie/zmiana monitora domyka WAV. Przed zmianą projektu zakończ zapis plikowy oraz ewentualne przypisanie muzyki. Poczekaj na **Recording saved**, potem pokaż nagranie w Finderze. Istniejące pliki nie są nadpisywane.

### Nagranie muzyki z TC w metadanych
1. W **Audio file recording** wybierz **Audio recording input**, **First channel** oraz **Mono** lub **Stereo**. Może to być inne wejście niż LTC; wyjście odsłuchu jest osobne. Wybory zapisują się w projekcie. Jeśli ta sama karta ma muzykę oraz LTC, wybierz kanał muzyki jako Mono; Stereo zapisuje wybrany i kolejny kanał.
2. Ustaw pozycję i odtwarzaj naprzód **1x** albo uruchom Follow LTC dla generatora. Pauza przed startem pozostaje w WAV; automatyczne klipy używają późniejszych odcinków 1x naprzód. Początek BWF korzysta z zegara realizacji i ustawionego offsetu. Sam monitor LTC pozostawia zegar wewnętrzny.
3. Naciśnij **Record audio + timecode…**, nadaj dostęp do mikrofonu, jeśli jest wymagany, i wybierz nową ścieżkę `.wav`. Wejście otwiera się w tle bez zmiany domyślnego urządzenia Maca i bez narzucania innej częstotliwości sprzętowej.
4. Sprawdź Recording audio i TC/zegar pierwszej próbki. Możesz rozpocząć ten zapis przed lub po **REC** przełączeń. Ma osobny start i koniec; REC miksera nie steruje nagraniem audio.
5. **Stop audio recording** domyka plik. Poczekaj na Recording saved i sprawdź WAV. **Automatically place finished audio by timecode** (domyślnie włączone) przygotowuje fragmenty dla pasujących zakresów utworów. Przy oczekiwaniu zakończ REC miksera lub usuń blokadę edycji, sprawdź rezultat i zapisz Cmd+S.

**Umieszczenie na timeline:** ukończone osobne nagranie zachowuje współrzędne TC/próbek i według nich ustawia użyteczne fragmenty. Każdy utwór otrzymuje link z In/Out; oryginał nie jest przycinany ani kopiowany. Surowy WAV LTC jest wykluczony. Zewnętrzny plik przypisany ręcznie zaczyna domyślnie przy początku utworu; inny adres ustal w polach z rozdziału 11.

[diagram:fileRecording|Trzy niezależne zapisy: surowy odebrany LTC, audio z metadanymi TC zegara realizacji oraz przełączenia miksera jako ujęcia timeline.]

[image:docs/assets/v0.9.5/audio-recording-pl-680.png|Nagrywanie plików audio: osobne wejście/kanał i Start/Stop, czas i TC pierwszej próbki. Scarlett oraz status nagrania pochodzą z testu bez uruchamiania sprzętu.|350]

### Automatyczne dopasowanie po nagraniu
**Automatically place finished audio by timecode** jest domyślnie włączone i zapisuje się z projektem. Wyłączone pozostawia WAV/BWF z metadanymi bez automatycznych zmian; **Place recorded audio** może przypisać ukończone źródło później. Przygotowanie działa w tle, a przyjęta zmiana projektu ma jeden Undo. Sprawdź i zapisz Cmd+S.

Dla istniejącej setlisty aplikacja przecina użyteczne odcinki nagrania z absolutnymi zakresami TC utworów i zapisuje ich źródłowe In/Out. Jeden plik może obejmować wiele piosenek. Przerwy i materiał poza setlistą pozostają w WAV bez dodatkowych utworów. Istniejące audio jest zachowywane. **Replace audio in selected song** jawnie przypisuje ostatnie ukończone nagranie tylko wybranej piosence, zastępując link/zakres, a nie plik na dysku. Wybrany wcześniej odsłuch Reference video audio pozostaje; do nowej muzyki wybierz Song audio recording lub Automatic.

Przy pustej setliście użyteczne odcinki tworzą utwory nazwane z pliku nagrania; zmień nazwę w Setlist manager. Zwykły zakres jest dzielony na końcu doby TC, więc materiał przez północ może utworzyć zakresy po obu stronach. Klipy obejmują pełne klatki projektu; ułamkowe próbki granic pozostają w WAV.

**Przykład 25 fps:** nagranie zaczyna się 00:59:55:00 i trwa 70 s. Utwór A od 01:00:00:00 trwa 30 s, B od 01:00:40:00 trwa 20 s. Zakresy tego samego pliku to **5-35 s** oraz **45-65 s**. Whole setlist nadal łączy utwory wizualnie, bez zmiany TC i usuwania oryginalnego dźwięku przerw.

### Zmiany zegara i uwagi dopasowania
Automatyczne klipy korzystają z odcinków **naprzód 1x** powiązanych z próbkami. Pauza, wstecz i inne szybkości nadal zapisują się w WAV, ale wymagają ręcznego przypisania. Gdy kilka odcinków przecina ten sam utwór, przypisywany jest pierwszy użyteczny, a późniejsze są zgłaszane; obecnie piosenka ma jeden zakres audio. Zmień In/Out, aby wybrać inną próbę. Nieznana pozycja próbki zdarzenia zegara blokuje automatyczne dopasowanie całego nagrania. Niezgodne fps i fragment krótszy niż pełna klatka są również zgłaszane.

Rezultat pokazuje liczbę przypisanych utworów, do sześciu uwag z sekundami źródła i liczbę dalszych uwag. Event log zachowuje podsumowanie/ścieżkę. Uwagi nie usuwają WAV. Przed odsłuchem sprawdź dostępność pliku i zakres.

### Oczekujące przypisanie, zapis i Quit
Blokada edycji, w tym ARM przy wyłączonej edycji live, REC przełączeń lub operacja dokumentu opóźnia przypisanie. Panel pokazuje **Recordings waiting for timeline placement**. Żądania zachowują kolejność FIFO i wracają do wykonania po udostępnieniu edycji. Zakończ REC, rozbrój lub odblokuj zgodnie ze stanem. Save/recovery zachowuje kolejkę i współrzędne TC/próbek ostatniego nagrania; chroniony projekt czeka z tym do odblokowania.

New/Open wymaga zakończenia zapisu WAV i przypisania. Przed Quit zakończ REC przełączeń. Przy zapisie plikowym lub kolejce zwykłe wyjście zatrzymuje/rozbraja zegar i czeka na WAV/sidecar oraz dozwolone przypisanie przed Save. Hasło zachowuje oczekujące żądanie w zapisie bez edycji timeline. Po otwarciu ostatnie ukończone źródło nadal jest dostępne dla Place/Replace. Zachowaj WAV i sidecar w dostępnej lokalizacji.

### Format WAV, zmiany zegara i finalizacja
Oba tryby zachowują **PCM 24-bit w rzeczywistej częstotliwości wejścia**. Opisane poniżej BWF i sidecar dotyczą osobnego nagrania muzyki/audio; surowy WAV LTC przenosi kod w sygnale. Writer używa RIFF i przechodzi na RF64 dla długich plików. **bext TimeReference** BWF zawiera adres pierwszej próbki jako liczbę próbek od północy; iXML zapisuje fps/DF i szczegóły zegara; opis BWF zawiera nazwy projektu/utworu. Kotwica korzysta z czasu callbacku sprzętu i zegara sterowania, a nie późniejszego odświeżenia UI. Bez próbek zapis pozostaje w oczekiwaniu; plik po błędzie nie jest pełną próbą.

Ciągły WAV ma jeden początkowy TC. Późniejsze seek, zmiana źródła/szybkości zegara i nieciągłości LTC są zapisywane w **`.wav.clock-events.json`**; nie zmieniają początkowego BWF ani nie wstawiają ciszy do pliku. Zachowaj JSON razem z WAV. Wyświetlany TC oznacza metadane, a nie słyszalny kanał LTC w nagraniu muzyki.

Kolejka zapisu jest ograniczona. Przeciążenie, niedostępne/zmienione wejście lub błąd dysku są zgłaszane i domykają przyjęty fragment; nie traktuj błędnego pliku jako pełnego nagrania. Stop opróżnia próbki i finalizuje nagłówki oraz sidecar. Zwykłe wyjście z aplikacji czeka na zakończenie. Nowe nagranie wymaga nowej nazwy.

### Opcje nagrywania materiału
| Opcja | Znaczenie / wartość domyślna |
| --- | --- |
| Rozdzielczość kamery / wejścia USB | Domyślna urządzenia, 720p (poprzednia wartość domyślna), 1080p. Zrestartuj capture po zmianie. Niedostępny preset zgłasza wyjaśnienie; DeckLink zachowuje wykryty format źródła. |
| Kodek wideo | H.264 (domyślnie), HEVC, ProRes 422 w MOV. Dostępność sprawdza writer tego Maca. |
| Jakość wideo | Standardowa lub Wysoka wartość docelowego bitrate H.264/HEVC; jakość ProRes wynika z kodeka. |
| Nagrywane kanały audio | No audio · video only zapisuje sam obraz. Wszystkie kanały źródła (domyślnie, do 32), Stereo i Mono zapisują wybrane/embedded audio. Stereo miesza większy układ do dwóch kanałów i pozostawia źródło mono jako mono. |
| Minimalne wolne miejsce · MB | 0-102400 MB, domyślnie 1024. 0 wyłącza próg. Folder i miejsce są sprawdzane przed zapisem; w nagrywaniu kontrola działa co dwie sekundy. |
| Limit zaniku sygnału · sekundy | 1-30, domyślnie 3. Brak początkowego wideo lub wymaganego audio zgłasza błąd; video-only nie oczekuje audio. Późniejszy zanik zapisuje poprawny fragment. |
| Automatyczne zatrzymanie · sekundy | Domyślnie 0/bez limitu, maksymalnie 86400. Korzysta z czasu mediów; zakończenie może przekroczyć żądaną długość o opóźnienie kontroli/callbacku i pakiet. |

Opcje należą do projektu. Zakończ zapis A/V przed ich zmianą. Rozdzielczość jest stosowana po ponownym uruchomieniu capture; pozostałe opcje kodowania są pobierane na początku zapisu.

### Zapis i zakończenie MOV
1. Uruchom capture i sprawdź obraz. Dla A/V wybierz właściwe wejście dźwięku; dla samego obrazu wybierz No audio · video only albo pozostaw kamerę/USB bez przypisanego wejścia audio.
2. Wybierz **Record video…** dla samego obrazu albo **Record video + audio…** dla A/V; działa również **Cmd+Option+R**. Wskaż nową lokalną nazwę MOV; istniejące pliki nie są nadpisywane.
3. Potwierdź **Recording video** lub **Recording video + audio**. Panel pokazuje czas mediów, wymiary, kodek, kanały/częstotliwość audio w A/V, zapisane bajty, wolne miejsce i kolejkę kodera powyżej 8 MB.
4. **Stop video recording / Zatrzymaj nagrywanie wideo** finalizuje plik. Poczekaj na zapisanie i pokaż materiał w Finderze. Gotowy MOV można przypisać utworowi jako referencję.

Zatrzymanie capture lub zamknięcie aplikacji również kończy aktywny zapis. Utrata/odłączenie źródła, zgubiona klatka w nagrywaniu, próg miejsca i limit długości zapisują odebrany poprawny fragment oraz pozostawiają przyczynę. Zgubiona klatka samego podglądu nie zatrzymuje capture. Brak początkowego wideo lub audio wymaganego w A/V, błędne/powtórzone/cofnięte znaczniki czasu, zmiana formatu i przeciążenie kodera nadal zgłaszają błąd; pliku po błędzie nie traktuj jako kompletnej próby.

Writer przechowuje ograniczoną kolejkę oryginalnych próbek niezależnie od ograniczanego podglądu. Znaczniki czasu capture zachowują przesunięcie A/V; liczba klatek podglądu nie określa liczby klatek zapisu. MOV A/V ma PCM 16-bit; video-only nie ma ścieżki audio. MOV nie zawiera jeszcze ścieżki TC z LTC projektu. Finalizacja ma limit 10 sekund. Companion może zakończyć aktywny zapis, ale wybór pliku i start są lokalne.

[note:Niezależne tryby nagrywania|Cmd+R zapisuje przełączenia jako ujęcia. Cmd+Option+R zapisuje obraz/audio do MOV. Record received LTC tworzy surowy WAV, a Record audio + timecode osobne audio WAV/BWF. Każdy ma własny status i zasady kończenia. Blokada projektu blokuje nowy REC przełączeń/WAV; działający zapis pliku można nadal zatrzymać.]


[image:docs/assets/v0.9.0/capture-options.png|Natywne sekcje opcji nagrywania, wirtualnych wyjść i wyboru kafelków, zgrupowane na ilustracji dla porównania.|540]

## 14. Sieć, Companion i MIDI
### Start i rzeczywisty status
Przenoś i zwijaj **Network server** jak inne panele. Poziomy/pionowy układ opisano w rozdziale 3; podpowiedzi identyfikują symbole ustawień i Companion. Start network server uruchamia HTTP i OSC; Stop network server zatrzymuje oba. Starting oznacza oczekiwanie, Running potwierdza gotowość obu nasłuchów. Osobne wskaźniki HTTP/OSC wskazują problem. Błąd, w tym zajęty port, zatrzymuje serwer i jest zgłaszany.

W Preferences > Network control wybierz porty i token o długości co najmniej 16 znaków. Domyślnie HTTP 8088, OSC UDP 9000. Copy operator link kopiuje adres z tokenem; Open operator page otwiera stronę. Używaj aktualnego adresu Maca w tej samej sieci; po zmianie IP skopiuj link ponownie.

Projekt zachowuje porty, tokeny i listę dostępów operatorów. Po otwarciu serwer jest zatrzymany: sprawdź ustawienia i uruchom go jawnie. Nowy projekt ma nowe tokeny; po zmianie konkretnego dostępu zaktualizuj właściwe połączenie/link.

[image:docs/assets/v0.9.6/network-pl-active-680x120.png|Network server jako niski szeroki panel: stan i porty obok Start/Stop oraz ustawień. Natywny fixture bez uruchamiania realnego nasłuchu.|110]

### Linki podglądu i uprawnienia sterowania
**Network access roles / Role dostępu sieciowego** oddzielają podgląd od poleceń:

| Dostęp | Zakres |
| --- | --- |
| Link reżysera | Podgląd wszystkich kamer, bez sterowania i endpointu feedback Companion. |
| Link operatora | Tylko podgląd wszystkich nadchodzących ujęć albo jednej przypisanej kamery, także jej oczekujących alternatyw. |
| Companion control token | Polecenia, pełny stan i feedback; ten token wpisz w połączeniu Companion. |
| Dotychczasowy token HTTP / OSC | Zgodny wcześniejszy token sterowania, dopóki Allow existing HTTP / OSC control token pozostaje włączone. |

Wpisz Operator link name, wybierz Camera access, kliknij **Create operator link** i **Copy link**. Reżyser ma osobny Copy link. Serwer filtruje dane linku kamery: zmiana `camera`, `view` lub `control` w adresie nie daje kolejki innej kamery ani sterowania. Pełny widok All upcoming cameras pozostaje dostępny dla linku podglądu bez ograniczenia do jednej kamery.

**Revoke link** natychmiast unieważnia link operatora/reżysera. **Revoke all monitor links** zmienia wszystkie tokeny podglądu i zachowuje nazwy/przypisania, aby skopiować nowe adresy. **Rotate control token** zmienia token Companion; zaktualizuj połączenie. Wyłączenie dawnego tokenu odcina go w HTTP i OSC, pozostawiając dedykowany token Companion. Unieważnienie nie cofa już wysłanego polecenia.

`GET /api/session` zwraca rolę, zakres kamery i canControl. Podgląd `/api/state` pomija pola edycji, mediów i konfiguracji urządzeń; `/api/control` i `/api/feedback` wymagają sterowania. Tokeny są zapisane w projekcie oraz kopiach odzyskiwania, bez szyfrowania. Nie używaj tokenu linku operatora/reżysera w konfiguracji Companion.

[diagram:networkAccess|Serwer oddzielnie autoryzuje linki podglądu i tokeny sterowania.]

### Bitfocus Companion / Stream Deck
**KosaEdit Control** dostarcza akcje, feedback i presety. W Companion **4.1.4+** użyj Modules > Import module package: `output/companion/companion-module-kosaedit-control-0.4.1.tgz`. Dodaj KosaEdit, wpisz adres Maca, port HTTP i token. Uruchom serwer; zacznij od odpytywania co **200 ms**.

Przeciągnij ARM, DISARM, REC, LTC i status miksera na Stream Deck. Feedback pokazuje automatykę, zegar, zapis, LTC i wyjścia; kamera może podświetlać kilka tras. Dla innego M/E/AUX zmień akcję oraz feedback. OFFLINE wygasza stary stan; API i fizyczne połączenie są oddzielne. Feedback nie mierzy klatki fizycznego przełączenia.

Dla pojedynczych poleceń pozostaje **Generic HTTP Requests**: adres `http://MAC_IP:8088`, POST `/api/control`, Content-Type `application/json` oraz nagłówek `Authorization: Bearer TOKEN`. Przykłady poleceń są w osobnym podręczniku Companion.

Numer kamery to ID projektu; indeks wyjścia i pozycja setlisty liczą się od 1, indeks makra od 0. Dostępne są ARM/DISARM/RESUME, PLAY/STOP, kamery na Program/Preview/AUX, makra, następny/poprzedni i wybrany utwór, seek, markery, jawny start/stop REC oraz synchronizacji LTC.

HTTP 202 oznacza walidację i przekazanie do aplikacji, nie klatkę ATEM-a. GET `/api/state`: stan operatora; `/api/feedback`: schemat 1; `/api/capabilities`: akcje. Nagłówek autoryzacji jest wspólny. Błędne komendy są odrzucane; stan publikowany około 5 razy/sekundę.

### Instrukcje, OSC i MIDI
W **Documentation** otwórz osobny PDF Companion PL lub EN. Źródła `docs/companion-pl.md`, `companion-en.md` oraz `companion-actions.json` zawierają konfigurację, komendy i odpowiedzi. JSON jest zestawem przykładów, nie plikiem importu Companion.

OSC `/kosa/arm` używa `,s` i tokenu; `/kosa/camera` używa `,si`, tokenu i ID kamery, na Program M/E 1. Dla innych tras i nowych akcji użyj HTTP. MIDI Note On 0-39 wybiera kamery 1-40; 60 ARM, 61 DISARM, 62 PLAY, 63 STOP, 64 RESUME, 65 następny utwór. Velocity 0 jest ignorowane. MIDI używa lokalnych źródeł CoreMIDI i KosaEdit Input ze stałą mapą. HTTP/OSC działają w LAN bez hostingu online ani TLS.

Moduł **0.4.1** / **API 0.7** obsługują J/K/L do 8x, signed speed, skoki do ujęć/markerów, alternatywną kamerę, odsłuch i stop capture. Identyfikatory istniejących akcji/feedbacku pozostają przy aktualizacji.

### Companion 0.4.1: edycja tekstu i kroki timeline
Przy aktualizacji z 0.2.0 zaimportuj paczkę **0.4.1**; identyfikatory dotychczasowych akcji i feedbacku pozostają. Nowa akcja **Timeline: step one frame / jump to adjacent cut** odpowiada strzałkom, z opcjonalnym zakresem Whole setlist. Wymaga ręcznego prowadzenia zegara: Follow LTC/holdover i REC przełączeń ją blokują. Przewija, zachowując trwające odtwarzanie wewnętrzne, ARM i zwykłą politykę seek.

**Edit cue name / description from text or variables** zastępuje nazwę, opis albo oba pola aktualnego, następnego lub widocznego w feedbacku ujęcia o wskazanym UUID. **Set camera default name for newly recorded cues** ustawia nazwę przyszłych bloków nagrywania, zachowując istniejące ujęcia; puste ustawienie przywraca nazwę kamery. Obie akcje obsługują zmienne Companion, używają aktualnej sesji dokumentu i oczekiwanej poprzedniej treści oraz odrzucają nieaktualną zmianę. Obowiązują hasło i uprawnienia edycji przy ARM. Akcje nie przewijają i nie przeładowują mediów. Save na Macu zachowuje zaakceptowane zmiany.

Dodaj preset statusu edycji/zaznaczenia i presety bieżącego/następnego opisu. Nowe zmienne obejmują **editing_allowed**, **project_locked**, **selected_cue_count**, **selected_cue_id**, **current_cue_notes**, **next_cue_notes** i **camera_N_default_shot_name**. Feedback rozróżnia zgodę na edycję, zaznaczenie i ARM. Instrukcja integracji zawiera dokładne akcje, przykłady HTTP i limity. Zarządzanie katalogami, import lokalnych mediów i sterowanie nagraniami WAV pozostają lokalne.

### Priorytet i ważność poleceń Companion
Zainstaluj moduł **0.4.1**, aby korzystać z nowej kolejki; **API 0.7 / Feedback 1** i ID akcji pozostają zgodne. **STOP / DISARM** usuwa wcześniejsze niewysłane zwykłe polecenia i przechodzi zaraz po aktywnym żądaniu HTTP. Zwykłe naciśnięcia wykonane później mogą działać normalnie. Identyczne oczekujące STOP/DISARM współdzielą wynik i nie przedłużają ważności.

Każde niewysłane polecenie ma **TTL 2 s** od naciśnięcia, także podczas rozwijania zmiennych. Brak/nieaktualny feedback odrzuca oczekujące zadania i blokuje nowe wysyłanie; stare polecenia nie wracają po reconnect. Zmiana konfiguracji/usunięcie połączenia również je unieważnia. Wysłane żądanie może się zakończyć i nie można go cofnąć przez TTL, reconnect ani STOP. Limit wynosi 32 polecenia łącznie z aktywnym; `202 Accepted` nadal oznacza przekazanie do aplikacji, bez potwierdzenia fizycznego. Rzeczywisty stan sprawdź w kolejnym feedbacku.

### Nazwy z połączenia ATEM
W Companion otwórz przeglądarkę zmiennych swojego połączenia ATEM i skopiuj rzeczywiste zmienne nazw wejść. W połączeniu KosaEdit wpisz **Camera-name mapping (JSON object)**, np.:

```json
{"1":"$(atem:input_1_name)","2":"$(atem:input_2_name)"}
```

To przykład: `atem` i identyfikatory zmiennych muszą odpowiadać Twojemu połączeniu. Klucze są **ID kamer KosaEdit**, nie fizycznymi input ID. Możesz mieszać zmienne i stałe nazwy.

Naciśnij preset **SYNC CAM NAMES** albo akcję **Sync configured camera names from Companion variables**. Wszystkie zmapowane nazwy są zatwierdzane razem, maksymalnie 40, z jednym Undo. Import działa przy ARM i zachowuje input ID oraz ujęcia. Pusta lub nierozwinięta zmienna odrzuca cały import. **Import one camera name from Companion** zmienia jedną nazwę. Zapisz projekt, aby zachować rezultat.

**Automatically sync these names after connection / reconnect** domyślnie jest wyłączone. Włączenie importuje raz po świeżym feedbacku połączenia/reconnect, bez powtarzania przy każdym pollu. Może zastąpić ręczne nazwy; użyj Sync, jeśli decyduje operator.

### Sterowanie i potwierdzenia
| Funkcja | Zastosowanie |
| --- | --- |
| J/K/L i Set timeline speed / direction | Drabinka do 8x; szybkość ze znakiem nie uruchamia zatrzymanego zegara. |
| Go to cue / marker | Skok do trwałego UUID, także przez zmienną next_cue_id lub next_marker_id. |
| Scheduled / alternative camera | Odpowiedź na aktualne, oczekujące pytanie; nie odtwarza starej decyzji. |
| Reference audio | Jawne mute, głośność i wyjście z listy urządzeń Maca. |
| Stop active video/audio capture recording | Domknięcie już działającego zapisu; start i wybór pliku nadal lokalnie. |

Feedback: gotowość wideo, faktyczne mute, pytanie o kamerę, aktywne ujęcie, kierunek. Zmienne: szybkość, nazwy kamer, bieżące/następne ujęcia/markery, odsłuch. Szczegóły w PDF Companion. Zgody wyjść i blokady seek/Follow LTC/REC obowiązują. HTTP nie potwierdza fizycznego cięcia.

## 15. Preferencje i wykaz ustawień
### Jedno okno preferencji i wyszukiwanie
Otwórz **KosaEdit > Preferences…**, **Workspace > Preferences…** albo **Cmd+,**. To jedno miejsce ustawień aplikacji, projektu, urządzeń i widoków. Dawne odwołania do Settings / Ustawienia w tej instrukcji wskazują odpowiadającą sekcję tego okna; koła zębate paneli nadal otwierają ją bezpośrednio. Samo przejście do sekcji nie uruchamia urządzeń ani automatyki.

**Search preferences** filtruje 19 sekcji według nazwy, tłumaczenia oraz słów kluczowych, np. LTC, audio, JKL, panele albo HyperDeck. Wielowyrazowe zapytanie wymaga wszystkich słów. Wyczyść pole, aby odzyskać pełną listę. Grupy pomagają odszukać ustawienia:

| Grupa | Sekcje |
| --- | --- |
| Application | User preferences; Timeline and playback; Workspace; Keyboard shortcuts. |
| Project and show | Project; Cameras; Inspector; Reference media; Match video by audio; Project media manager; Project protection; Policies. |
| Devices and network | Switcher; HyperDeck; LTC input; Capture; Network control. |
| Views and diagnostics | Operator and director views; Event log. |

**Timeline and playback** zbiera układ osi, Whole setlist, Follow playhead, Focus timeline, wysokość torów **36-120 pkt**, logarytmiczny zoom, magnes sąsiadów i wskaźnika, Beat grid/Snap, Ripple scope, Auto scene oraz szybkość odtwarzania **0,25x-8x**. Korzysta z tych samych wartości co pasek timeline; nie tworzy drugiego zestawu ustawień. Zapisz projekt po zmianie. Follow LTC i REC zachowują ograniczenia ręcznej szybkości.

**Workspace** zawiera pełne zarządzanie dokami, rozmiarami, układami i grupami okien bez otwierania drugiego formularza. **Keyboard shortcuts** konfiguruje klawisze/modyfikatory wszystkich 36 akcji timeline z kontrolą konfliktów/rezerwacji, Default/Reset i włączeniem skrótów opisów, obok stałych poleceń aplikacji. Ćwiczenia montażowe i domyślne skróty są w rozdziale 7.

[image:docs/assets/v0.9.7/preferences-timeline-pl.png|Preferences: jedna lista ustawień i kontrolki Timeline and playback, wspólne z paskiem osi. Prywatny natywny widok testowy.|440]

### Preferencje operatora
User preferences ustawia język, zachowanie startu, domyślne przesuwanie zawartości utworu, długość nowego ujęcia, procent chwilowej zmiany szybkości, wygląd Cue list oraz opcje dużego wideo. Ustawienia pozostają dostępne lokalnie i są zapisywane z projektem; otwarcie projektu przywraca jego zestaw preferencji. Lista ostatnich plików pozostaje lokalna.

| Ustawienie | Zakres / znaczenie |
| --- | --- |
| New shot duration · seconds | 0,04 s-24 h; dokładna edycja może wydłużyć utwór w granicach Auto scene i doby TC. |
| Temporary speed adjustment · percent | 1-50%; domyślnie 5%. |
| Cue row height / Cue text size | 24-80 pkt / 10-24 pkt; wysokość jest dopasowana do tekstu. |
| Follow the active cue | Przewija listę do nowego aktywnego ujęcia. |
| Video preview | Fill oraz osobne nakładki timecode i kamer. |

**Export user preferences** zapisuje wersjonowany JSON. **Import user preferences** stosuje odczytaną konfigurację; Reset user preferences przywraca domyślne wartości. Eksport nie zawiera projektów, ostatnich ścieżek, tokenów sieciowych ani uprawnień miksera. Układ paneli przenosisz osobnym eksportem Workspace.

### Projekt a lokalne presety
Zapis projektu zachowuje bieżący układ i preferencje stanowiska. Nazwane presety układu i historia ostatnich plików pozostają na tym Macu. Eksport preferencji i Workspace to niezależne pliki bez tokenu projektu. Ścieżka z innego komputera nie zatwierdza samodzielnie zewnętrznego narzędzia ani nie wybiera przypadkowego interfejsu.

[page]

### Gdzie skonfigurować daną funkcję
Panel boczny ustawień pokazuje jeden moduł naraz; koło zębate panelu otwiera jego właściwą sekcję. Poniższe zestawienie uzupełnia dokładne procedury opisane wcześniej.

| Sekcja | Konfiguracja |
| --- | --- |
| Projekt | Nazwa/fps, TC/długość/BPM utworu, katalogi nazw i opisów, pliki/import/eksport. |
| Mikser | Tryb próbny/live, host/połączenie/odczyt, liczba wyjść wirtualnych i widoczne kafelki. Przycisk Output control otwiera osobno uprawnienia M/E/AUX, zapis przełączeń i zgodę na makra. |
| Wejście LTC | Urządzenie/kanał, monitor/follow/status, format projektu, offset, zanik/holdover. |
| Polityki | Przejęcie ręczne, skoki, relock, przerwy, reconnect, edycja przy ARM i automatyczny wybór utworu. |
| Sterowanie sieciowe | Porty HTTP/OSC, token projektu, start/stop, linki operatorów i MIDI. |
| Capture | Źródło, SDI/HDMI/format albo kamera/audio, podgląd, rozdzielczość, MOV/miejsce/długość oraz niezależny WAV. |
| Media referencyjne | Pliki i segmenty, TC/metadane/proxy, zaufane narzędzia, wyjście/mute/głośność. |
| Kamery | Mapowanie, nazwy/operatorzy, domyślne tytuły REC, dostęp do list opisów, dodawanie/usuwanie. |
| Widoki operatora i realizatora | Zakres, sekcje/kolejność, rozmiar tekstu/torów i pola ujęć. |
| Ochrona projektu | Ustawienie/zmiana/usunięcie hasła, blokada i odblokowanie edycji. |
| Inspector | Szczegóły wybranej kamery/ujęcia i dokładny czas. |
| Dziennik zdarzeń | Komunikaty działania i dostosowanie układu. |
| Preferencje użytkownika | Start programu, długość/retiming, Cue list i nakładki dużego wideo. |
| Timeline and playback | Układ osi, wysokość torów 36-120 pkt, zoom, magnes, beat, ripple i szybkość. |
| Workspace | Pełne zarządzanie panelami, dokami, grupami okien oraz zapisanymi układami. |
| Keyboard shortcuts | 36 przypisań timeline, konflikty/rezerwacje, Default/Reset; włączenie opisów i stałe polecenia aplikacji. |
| HyperDeck | Osobne połączenie Ethernet, transport/REC i jawna synchronizacja odtwarzania. |
| Match video by audio | Analiza ścieżek, propozycje, osobny podgląd i zatwierdzenie fragmentu wideo. |

## 16. Ochrona edycji hasłem
### Ustawienie, blokowanie i odblokowanie
Otwórz **Ustawienia > Ochrona projektu**. Podaj nowe hasło mające co najmniej **8 znaków**, powtórz je i wybierz **Ustaw hasło projektu**. Zapisz projekt, aby zachować dane weryfikacji. Sesja pozostaje odblokowana do użycia **Zablokuj projekt**, przycisku kłódki głównego okna, menu Workspace lub **Cmd+Option+L**.

Chroniony projekt otwiera się ponownie **zablokowany**. Kłódka, ten sam skrót lub ustawienia ochrony otwierają formularz hasła; wpisz je i wybierz Odblokuj projekt. Błędne hasło zachowuje blokadę. Weryfikacja działa poza zegarami UI i sterowania; wynik dotyczący poprzedniego projektu nie odblokuje kolejnego.

### Co działa przy blokadzie
| Funkcja | Zachowanie |
| --- | --- |
| Edycja projektu/timeline | Nowe ujęcie, wklejanie, przeciąganie, przycinanie, nazwy kamer, opisy, setlista, katalogi i Undo edycji są zablokowane. |
| Zegar i realizacja | Odtwarzanie, dostępne w danym stanie J/K/L, LTC i sterowanie mikserem działają dalej. Blokada nie rozbraja ani nie zatrzymuje realizacji. |
| Widoki operatorów i sieć | Podgląd oraz feedback działają; to blokada edycji, nie wyłączenie serwera. |
| REC przełączeń | Nie może wystartować; przed blokadą zakończ go, ponieważ zmienia ujęcia timeline. |
| MOV obrazu i dźwięku | Nagrywanie może trwać, ponieważ zapisuje oddzielny plik mediów. |

### Zmiana albo usunięcie hasła
Najpierw odblokuj projekt. Rozwiń **Zmień lub usuń hasło**, wpisz obecne hasło i nowe dwukrotnie, a następnie wybierz Zmień hasło; albo wybierz Usuń hasło. Zapisz zatwierdzoną zmianę. Niezgodne nowe hasła i błędne obecne hasło są wyjaśniane bez zastępowania istniejących danych ochrony.

[warning:Blokada edycji nie jest szyfrowaniem|Projekt JSON, ścieżki mediów i token sieciowy są czytelne poza KosaEdit. Hasło blokuje edycję w aplikacji, ale nie chroni przed osobą mogącą bezpośrednio zmienić plik. Program nie ma odzyskiwania hasła. Zachowaj hasło i kontrolowaną kopię zapasową.]

Sterowanie sieciowe używa zapisanego tokenu dostępu, nie hasła projektu. Udostępniaj go upoważnionym osobom. Odblokowanie nie nadaje nowych praw do wyjść; wybór zarządzanych M/E/AUX nadal obowiązuje.


[image:docs/assets/v0.9.0/project-protection.png|Ochrona edycji projektu jest niezależna od odtwarzania i bieżącego sterowania.]

## 17. Diagnostyka i odbiór sprzętowy
### Eksport raportu do diagnozy
Po przycięciu, opóźnionym cięciu albo problemie połączenia otwórz **Preferences > Event log > Export diagnostic report…** i wybierz nowy folder. Raport zawiera **session.json** (wersja, system, liczby, tryb), **session.log** i zachowane starsze logi, **performance.json** (ograniczony ślad sterowania) oraz **interface.json** (dostępność głównej pętli). Media nie są kopiowane, a aktywne tokeny są maskowane w dzienniku. Pozostałe komunikaty mogą zawierać nazwy plików lub informacje urządzeń; przejrzyj je przed udostępnieniem.

Ślad realizacji zachowuje do **8192 zdarzeń** i raportuje liczbę nadpisanych wpisów, p95/p99 oczekiwania w kolejce, p95 odczytu potwierdzenia, wiek/liczbę oczekujących komend, przerwy zegara ponad 20 ms i opóźnione komendy. Komenda bez potwierdzenia po 250 ms zapisuje commandDelayed; nie jest automatycznie ponawiana. Etapy scheduled, enqueued, sent, observed, failed/cancelled i routingOverflow oddzielają zajęty adapter od problemu widoku. Observed oznacza odbiór informacji przez Maca, nie dokładną klatkę fizycznego wyjścia. Brak próbek oznacza puste pole, nie potwierdzone zerowe opóźnienie.

Próbkowanie interfejsu działa co **100 ms**, przechowuje do 3600 próbek i pokazuje p95/p99/maksimum dodatkowego opóźnienia oraz liczbę przerw ponad 60 ms względem planowanego impulsu. To dostępność głównej pętli, nie pomiar FPS. Dziennik w tle rotuje pliki o ograniczeniu 2 MB; błąd dysku nie zatrzymuje sterowania.

Do porównania zapisz wielkość projektu, widok/zoom, źródło i szybkość odtwarzania oraz kolejność czynności. Powtórz ten sam scenariusz i wyeksportuj raport, zanim ślad zostanie nadpisany. Przyspieszone odtworzenie dwóch godzin wirtualnej realizacji obejmuje 1 440 000 impulsów i 21 600 odcinków Program/Preview/AUX z kontrolą sum na wyjściach. To test logiki, nie dwugodzinny test czasu rzeczywistego na sprzęcie. ATEM/LTC/audio/capture nadal sprawdź na docelowym zestawie.

### Typowe sytuacje
| Objaw | Co sprawdzić |
| --- | --- |
| Brak połączenia ATEM | IP, podsieć, Ethernet, zainstalowany ATEM Switchers; porównaj z ATEM Software Control. |
| Waiting for LTC mimo sygnału | Wybrana karta i kanał, dostęp do mikrofonu, poziom bez przesterowania, zgodność fps/DF. |
| Automat nie przełącza | ARM, stan pause/relock, Project check, poprawny utwór i trasa, dostępność wejścia na tym M/E/AUX. |
| Nie można przesunąć ujęcia | Blokada przy ARM, granice utworu, kolizja na tej samej trasie. Sprawdź podwiersze innych kamer. |
| Brak video / MXF | Dostępny oryginał i proxy, zgodny zakres In/Out, TC we fragmencie; utwórz ProRes dla kodeku niedostępnego w macOS. |
| Brak odsłuchu referencji | Źródło Listening source i plik, odtwarzanie naprzód, Unmute reference audio, Volume powyżej 0% i dostępne Audio output. Dla Reference video audio sprawdź ścieżki w proxy; stary niemy proxy utwórz ponownie z oryginału. |
| Tablet nie odświeża | Serwer włączony, poprawny link/token, wspólna sieć, port dostępny, adres Maca aktualny. |
| Brak obrazu capture | Uprawnienia kamery dla AVFoundation; Desktop Video, kabel i format dla DeckLink; dostępność karty na liście. |
| Capture nie rozpoczyna zapisu | Najpierw uruchom capture. Dla video-only wybierz No audio · video only; dla A/V sprawdź wybrane wejście, zgodę mikrofonu i napływ próbek. Sprawdź też zajęte zapisy/finalizację oraz lokalizację MOV. |

### Poprawka zamknięcia programu przy przeciąganiu wskaźnika w 0.10.1
Użyj **KosaEdit 0.12.1 (38)** lub nowszego, jeżeli aplikacja zamyka się podczas przeciągania wskaźnika przy krawędzi widocznego timeline, zwłaszcza szerokiego lub przybliżonego. Starsze wersje mogły ponownie wywoływać scrub z synchronicznej aktualizacji zegara. Poprawka oddziela odświeżanie obrazu od wejścia myszy/timera i blokuje zagnieżdżone polecenia seek. Automatyczne przewijanie przy krawędzi, Follow i J/K/L pozostają dostępne. Otwórz ostatni zapis projektu lub kopię odzyskiwania i sprawdź pozycję przed wznowieniem realizacji. Potwierdzone raporty dotyczą przeciągania wskaźnika; nie dowodzą osobnego błędu samego przewijania kółkiem myszy.

### Sprawdzenie WAV i wczytanego projektu
| Objaw | Co sprawdzić |
| --- | --- |
| Stary timeline po Open | Potwierdź Project loaded, nową nazwę/liczniki i wybrany utwór. Porównaj charakterystyczne ujęcie dwóch projektów; zmiana przebudowuje natywny timeline. |
| Zapis czeka na próbki | Wejście/kanał, dostęp do mikrofonu i rzeczywisty odbiór. Dekodowanie LTC nie jest wymagane przy zwykłym audio. |
| TC muzycznego WAV różni się od generatora | Źródło zegara, Follow LTC i offset. Sam monitor wejścia nie prowadzi zegara realizacji. |
| WAV zachowuje jeden TC po seek | Zachowaj `.wav.clock-events.json`; BWF opisuje pierwszą próbkę, a sidecar późniejsze zdarzenia. |
| Follow wymaga kolejnych kliknięć | Wybierz właściwy kanał Scarlett i poczekaj na sygnał/uprawnienia. Pierwsze naciśnięcie włącza follow, kolejne wyłącza. |

### Odbiór na docelowym zestawie
Przed próbą zapisz wersję aplikacji, Mac/macOS, model i firmware miksera, ATEM SDK, tryb obrazu, generator i fps, kartę/kanał audio, sieć, Desktop Video i ustawienia polityk. Każdy test oznacz jako niewykonany, zaliczony, niezaliczony lub nie dotyczy, z logiem i nagraniem.

- Sprawdź wszystkie źródła, M/E, Preview i AUX; tę samą kamerę na trzech trasach jednocześnie.
- Odbierz LTC kolejno przez SSL i Focusrite. Sprawdź utratę, powrót, skok do przodu/cofnięcie oraz formaty DF/NDF.
- Wykonaj ARM/DISARM/RESUME, ręczne przejęcie i powrót Ethernetu, także w połowie przejścia.
- Nagraj powrót CAM 1 > CAM 2 > CAM 1 oraz powtórkę fragmentu. Sprawdź długości, brak kolizji i Undo.
- Sprawdź odczyt LTC bez synchronizacji, potem Follow/Stop following, bez automatycznego ARM.
- Sprawdź Sony MXF, TC 50→25, proxy i granice segmentów; setlistę poziomo, markery, Director, tablet, Companion oraz minimalizację.
- Nagraj fizyczny Program i LTC na wspólnej osi. Zmierz co najmniej 100 CUT do kalibracji, potem serię 1000 do odbioru. Zapisz błąd każdej zmiany względem planowanej klatki; cel to ±1 klatka bez braków i duplikatów.
- Rozpocznij surowy WAV LTC i muzyczny WAV niezależnie od REC miksera. Sprawdź próbki, TC pierwszej próbki BWF, JSON po skoku oraz poprawne wyjście z aplikacji.
- Zapisz dwa projekty z innymi ujęciami przy takich samych zakresach utworów. Wczytuj naprzemiennie, sprawdzając brak starych bloków/etykiet, waveformy wszystkich utworów, kolory/opisy, dwuklik setlisty i drag/zwijanie paneli.
- Przeprowadź pełną próbę 60-120 minut z capture i operatorami. Zachowaj projekt, ustawienia, logi i pomiar.



## 18. HyperDeck przez Ethernet
### Połączenie i odczyt stanu
**Preferences > HyperDeck** udostępnia sterowanie HyperDeck Extreme i modelami zgodnymi z [HyperDeck Ethernet Protocol](https://documents.blackmagicdesign.com/DeveloperManuals/HyperDeckEthernetProtocol.pdf?_v=1734940810000). Wpisz **HyperDeck IP address or hostname**, port TCP, domyślnie **9993**, i naciśnij **Connect**. Dostępne polecenia zależą od modelu, firmware oraz zgłoszonej listy funkcji. Obsługa protokołu nie zastępuje próby na fizycznym urządzeniu.

Otwarcie projektu przywraca konfigurację, ale nie łączy urządzenia, nie włącza synchronizacji i nie uruchamia nagrywania. Połączenie jest niezależne od ATEM oraz serwera HTTP/OSC KosaEdit. Status pokazuje model/firmware, TC urządzenia, transport, szybkość, slot/nośnik, pozostały czas nagrywania, klipy i błędy. **Refresh** odświeża odczyt po zmianie nośnika lub nagrywaniu. **Status refresh interval**: 0,25-5 s, domyślnie 0,5 s; zmień przed połączeniem.

Włącz remote control na urządzeniu albo jawnie **Enable session override** dla bieżącego połączenia. **Release session override** zwalnia to uprawnienie. Program nie zapisuje trwałej zmiany zdalnego sterowania w konfiguracji sprzętu. Po błędzie/timeout połącz ponownie; polecenia transportu nie są automatycznie odtwarzane po odzyskaniu łączności.

### Ręczne odtwarzanie i nagrywanie
| Kontrolka | Działanie |
| --- | --- |
| Play, Speed | Odtwarzanie przy wybranej szybkości: do 8x w przód i wstecz, zgodnie z obsługą urządzenia. |
| Pause | Zatrzymanie pozycji poleceniem Stop protokołu; nie ma osobnego polecenia pause na łączu. |
| Stop | Zatrzymanie odtwarzania lub zakończenie działającego nagrania. |
| Loop / Single clip | Pętla oraz pojedynczy klip w parametrach Play. |
| -1f / +1f, Jog backward / forward | Ruch klatkowy przy dostępnej obsłudze polecenia. |
| Shuttle | Przewijanie przy wybranej szybkości. |
| Go to timecode | Przejście do wpisanego adresu HH:MM:SS:FF. |
| Clips on deck / Cue selected clip | Wybór klipu według ID, nazwy i długości, następnie jego ustawienie do odtworzenia. |
| Record | Start nagrywania na zamontowanym, niezablokowanym dysku z możliwością zapisu; opcjonalna nazwa. |

Przed Record sprawdź źródło wejściowe, format i nośnik na HyperDeck. Aplikacja nie konfiguruje wejścia, kodeka ani record trigger. **Waiting for recording confirmation…** oznacza żądanie; czerwone **REC** pojawia się dopiero po potwierdzonym stanie record urządzenia. Samo ACK nie potwierdza nagrania. Błąd wejścia/dysku jest zgłaszany. Zatrzymaj nagranie przed zmianą odtwarzania albo pozycji.

**Disconnect nie zatrzymuje nagrania urządzenia.** Użyj Stop świadomie i potwierdź stan HyperDeck. Nagranie sprzętowe jest oddzielne od REC przełączeń, Capture MOV i WAV/BWF. Moduł nie udostępnia formatowania/usuwania, restartu, edycji playlist ani trwałej konfiguracji sprzętu.

STOP ma pierwszeństwo po odpowiedzi na bieżące polecenie HyperDecka i odrzuca niewysłane żądania transportu/nagrywania. Odrzucona kolejka nie pozostawia fałszywego oczekiwania REC. Niewysłane kolejne pozycje absolutne lub szybkości mogą być łączone; względne kroki i zapis zachowują znaczenie. Po Stop sprawdź rzeczywisty stan pokładu.

### Jawna synchronizacja z timeline aplikacji
**Follow application timeline** pozwala powiązać zegar realizacji z odtwarzaniem HyperDeck. Najpierw połącz urządzenie, udostępnij remote control i zakończ nagrywanie. Ustaw mapowanie, potem naciśnij **Enable timeline follow**. Samo ARM nie uruchamia tej funkcji; jej stan włączenia nie jest zapisywany i wymaga ponownej decyzji po każdym połączeniu.

| Pole | Znaczenie |
| --- | --- |
| Deck target | Deck timeline: bezwzględna klatka timeline urządzenia; Frame inside clip: pozycja wewnątrz wybranego Clip ID. |
| Application anchor frame | Klatka projektu odpowiadająca punktowi odniesienia HyperDeck. Pod polem jest TC projektu. |
| Deck anchor frame | Klatka urządzenia odpowiadająca punktowi aplikacji; w trybie klipu jest względna względem klipu. |
| Offset in frames | Dodatkowe przesunięcie ze znakiem. |
| Drift tolerance | Dopuszczalny błąd 1-250 klatek; domyślnie 8. |
| Minimum correction interval | Odstęp korekt 0,5-30 s; domyślnie 2 s. |

**Przykład przy 25 fps:** Application anchor frame = 90000, Deck anchor frame = 0 i Offset = 0. Projekt 01:00:00:00 odpowiada klatce 0 urządzenia. Przy tym samym fps po 250 klatkach aplikacji celem jest 250. Tryb klipu odnosi te klatki do wybranego Clip ID; nie do TC nagrania zapisanej kamery.

Synchronizacja przekazuje start/stop, szybkość, ręczne skoki i skoki LTC; stabilne odtwarzanie nie wysyła seek co klatkę. Sporadyczna korekta dryfu wymaga świeżego odczytu urządzenia i respektuje tolerancję/odstęp. Przed mapowanym zakresem HyperDeck otrzymuje Stop i czeka. Wykryta niezgodność fps lub wyjście poza zakres zatrzymuje synchronizację. Mapowanie wewnątrz klipu wymaga zgłoszonej obsługi odpowiednich poleceń.

Follow **nigdy nie wysyła Record**. Ręczny transport, start nagrywania sprzętowego, rozłączenie oraz zmiana projektu wyłączają follow. **Disable timeline follow** kończy synchronizację jawnie. Nie myl jej z **Follow** przewijającym obraz timeline ani **Follow LTC / LTC LOCK** wybierającym źródło zegara aplikacji. Sprawdź mapowanie i rzeczywisty obraz na próbie przed realizacją.

## 19. Informacje techniczne i granice wersji
### Dokumenty formatu
Wejście korzysta z zasad [Apple TN2091: Device Input Using the HAL Output Audio Unit](https://developer.apple.com/library/archive/technotes/tn2091/_index.html). BWF TimeReference opisuje [EBU Tech 3285: Broadcast Wave Format](https://tech.ebu.ch/docs/tech/tech3285.pdf). To specyfikacje przechwytywania i metadanych, a nie potwierdzenie zmierzonej dokładności ATEM/karty.

### Podział programu
| Warstwa | Odpowiedzialność |
| --- | --- |
| KosaCore | Modele, TC, timeline, walidacja, edycja i metadane mediów. |
| Conductor | Kolejka zegara/sterowania, LTC, holdover, przejęcia i zapis próby. |
| KosaHardware | LTC, adapter ATEM, capture DeckLink/AVFoundation. |
| CATEM / CDeckLink | Mosty C++ do bibliotek producenta ładowanych dynamicznie. |
| AppStore / SwiftUI | Projekt, Undo/Redo, zapis, odtwarzanie, proxy i widoki. |
| RemoteControl | HTTP, OSC i CoreMIDI przez wspólną logikę sterowania. |

Conductor wysyła zamiary timeline do adaptera, który sprawdza dostępne wejścia, wyjścia i przejścia. ATEM jest sterowany przez SDK po Ethernet. HTTP/OSC sterują KosaEdit. Panel statusu potwierdza odczyt miksera; plan ujęć nie zastępuje tego odczytu.

### Budowanie i testy
`zsh Scripts/release-gate.sh` uruchamia pełną bramkę regresji i zapisuje manifest SHA-256 wejść w build/release-validation.json. `zsh Scripts/test.sh` uruchamia jej zestawy bez pakowania. Domyślne `zsh Scripts/build-app.sh` wymaga bramki, buduje w świeżym katalogu, sprawdza komplet sześciu PDF/modułu/narzędzi i podpisuje przed publikacją. `--validated` używa wyłącznie nadal zgodnego poprawnego manifestu; zmiana kodu lub zasobów wymaga ponownej walidacji. `Scripts/test-network.py` sprawdza serwer z wirtualnym projektem demo. Wyniki oprogramowania i odbioru sprzętowego zapisuj oddzielnie.

### Płynność timeline i zadania w tle
Podświetlenia aktywnych ujęć aktualizują się osobno od budowania geometrii, a resizing ponownie wykorzystuje przygotowane dane. Geometria, etykiety i media mają oddzielne rewizje: nazwy, opisy i biblioteki odświeżają teksty bez przebudowy niezmienionej geometrii i ponawiania waveformów. Rewizja języka unieważnia tekst dopiero po zmianie tłumaczeń, zamiast haszowania ich w trakcie rysowania. HyperDeck ma własny obserwowany stan i kolejkę sieciową; jego TC nie wymusza przebudowy całego timeline. Paski operatora odświeżają mały obszar i przestają animować ukryte okno.

Dopasowanie audio strumieniuje próbki do fingerprintu w tle, bez dekodowania obrazu ani otwierania wyjścia audio. Ograniczony cache zachowuje ostatnie odczyty dla niezmienionych plików; kolejna analiza tego samego koncertu może ominąć ponowne dekodowanie. Wynik i samo Apply nadal są sprawdzane względem dokumentu i plików. Nie oznacza to stałej szybkości dla wszystkich kodeków i długości materiału.

### Priorytet ATEM i zapis zdarzeń przełączeń
Oczekujące komendy sterujące mają pierwszeństwo przed oczekującymi odczytami dodatkowego stanu. Trwające wywołanie SDK musi się zakończyć; nie jest przerywane, a SDK nadal działa sekwencyjnie. Makra/AUTO nie są powtarzane ani łączone. Ogranicza to zbędne oczekiwanie, bez gwarancji stałego opóźnienia zajętego/odłączonego miksera.

Callbacki Program, Preview i AUX zapisują monotoniczny czas odbioru na Macu w kolejce do **4096 zdarzeń**. Wątek zegara odczytuje zdarzenia i mapuje REC do niedawnej historii zegara. Pozostaje zabezpieczający odczyt stanu, także około 40 ms podczas REC. Krótkie przełączenie i powrót między odczytami może więc zachować callback; przepełnienie jest raportowane. Czas odbioru nie gwarantuje dokładności fizycznej klatki.

### Płynność zegara i podglądu
Timecode i wskaźnik korzystają z dokładnej pozycji zegara, razem z ułamkiem klatki. Formatowanie widocznego timecodu jest współdzielone; Cue list odświeża zmienione wiersze, a podążanie timeline zachowuje stabilne etykiety. Stan sieciowy jest przygotowywany poza głównym wątkiem z ograniczoną kolejką. Jawne pozycjonowanie wideo korzysta z zegara i jednej kolejki seek; ciągły odsłuch utrzymuje wybrane tempo bez automatycznego doganiania. Kontrola zatrzymanego odtwarzacza działa maksymalnie 10 razy na sekundę. Te zmiany ograniczają zbędną pracę; płynność obrazu i opóźnienie fizycznego wyjścia zależą także od materiału, Maca i miksera.

### Bieżące ograniczenia
Wersja prywatna po wcześniejszych próbach użytkownika z ATEM-em; zmienione czasy, REC i zapis nadal wymagają odbioru na docelowym ATEM/LTC/UltraStudio. Dokładność jednej klatki wymaga pomiaru całego toru i kalibracji po zmianie sprzętu, firmware lub formatu. DISARM nie cofa komendy odebranej przez mikser. Płynność 60 Hz dotyczy interfejsu.

Próbka MXF nie potwierdza wszystkich kodeków FX6; część wymaga proxy. REC zapisuje wybrane trasy Program/Preview/AUX. Wideo ma jeden fragment na utwór i linkowane pliki. MIDI ma stałe mapowania. HTTP/OSC mają projektowe role podglądu/sterowania i działają w LAN; bez hostingu internetowego i TLS. Część komunikatów technicznych może pozostać po angielsku.

Pełne scenariusze są w `docs/ACCEPTANCE.md`. Ten podręcznik jest planem obsługi i odbioru, a nie dowodem zaliczenia testów sprzętowych.

[diagram:clock|Odbieranie LTC, prowadzenie nim zegara i uzbrojenie wyjść to osobne decyzje operatora.]

### Stan możliwości
| Możliwość | Bieżąca wersja |
| --- | --- |
| Edytor macOS, timeline, katalogi i układ | Wdrożone z zapisem/odtwarzaniem projektu i Undo. |
| Wirtualne M/E/Preview/AUX, zegary i widoki operatorów | Wdrożone; pozwalają na odizolowaną próbę bez fizycznego miksera. |
| Fizyczny ATEM po sieci i wejście LTC/audio | Adaptery wdrożone; dokładność produkcyjna wymaga pomiarowego odbioru sprzętu. |
| Nagrywanie obrazu/dźwięku DeckLink/AVFoundation | Wdrożone; kodeki zakodowano/odkodowano w testach syntetycznych, odbiór długich prób sprzętowych pozostaje osobny. |
| HyperDeck TCP i synchronizacja odtwarzania | Wdrożone z wykrywaniem możliwości; fizyczny HyperDeck Extreme wymaga osobnego odbioru. |
| Dopasowanie wideo po muzyce | Wdrożone propozycje z Preview/Apply; wynik wstępny wymaga oceny, bez gwarancji jednej klatki. |
| Ruch kamer PTZ | Niewdrożony; wybór źródła nie porusza kamerą PTZ. |
| Inne marki, pełna edycja keyerów/SuperSource/miksera audio | Brak w bieżącym interfejsie. Złożone ustawienia ATEM przygotuj na mikserze; odpowiednie makra używają świadomie nadanej zgody. |
| Hosting internetowy, współpraca online, szyfrowane projekty z mediami | Niewdrożone. Serwer jest lokalną usługą sterowania/podglądu LAN; media są linkowane, opcjonalnie zebrane do przenośnego folderu projektu. |

Wartość ±1 klatki w odbiorze jest celem pomiaru, nie certyfikatem programu. Offset wymaga kalibracji po istotnej zmianie sprzętu, firmware lub formatu. Zachowuj sprawdzoną kopię projektu i zapisuj odbiór sprzętu osobno od wyników testów oprogramowania.

