# KosaEdit 0.2.0 — test zmian

Data: 12 października 2026. Apple Silicon, macOS, Apple Command Line Tools.

## Testy kodu

**98 testów zaliczonych**: 61 Swift Testing, 16 regresji rzeczywistego Conductor oraz 21 regresji rzeczywistego AppStore z SwiftUI/Combine. Testy sprzętu używają atrap lub walidacji bez połączenia; nie potwierdzają fizycznych wyjść.

Nowe przypadki obejmują:

- użycie kamery we wszystkich utworach i trasach, także w wyłączonych ujęciach;
- przepisywanie i usuwanie ujęć przy usunięciu kamery, zachowanie identyfikatorów oraz atomowe Undo;
- blokadę usunięcia mapowania kamery podczas otwartego REC;
- kolizje na tej samej trasie między różnymi kamerami, magnes obu granic, resize i ograniczenie do sceny;
- dozwolone jednoczesne użycie tej samej kamery na Program/Preview/AUX;
- przesuwanie markerów i zatrzymywanie na granicach utworu;
- ograniczanie kanału audio do wybranej karty oraz oddzielenie odebranego LTC od zegara holdover;
- duplikowanie i edycję długości przez pole liczbowe bez nowych kolizji;
- zgodność starszego `videoPath`, zakresy wideo, prawdziwe 29.97 DF i odrębne fragmenty tego samego pliku w utworach;
- rzeczywisty AVPlayer: wczytanie wygenerowanego filmu 10 s, domyślne wyciszenie, pozycję źródła 4 s przy uwzględnieniu Source In oraz pauzę na Source Out.

Skrypt `Scripts/test.sh` obejmuje wszystkie zestawy. Próba AppStore generuje swój własny film i używa osobnego identyfikatora aplikacji oraz pliku odzyskiwania. Nie uruchamia GUI ani fizycznych wyjść. Regresje Conductor ponowiono po dodaniu aktywności procesu dla zegara, LTC, REC i uzbrojonej automatyki.

## Próba interfejsu

W oddzielnych kopiach QA/Smoke/Window Test sprawdzono:

1. Przeniesienie panelu Cameras z lewej na prawą stronę i powrót do presetu edycji.
2. Ostrzeżenie CAM 1: 3 ujęcia w utworze, z wyborem przypisania albo usunięcia ujęć.
3. Przypisanie do CAM 2 i Undo przywracające CAM 1 oraz ujęcia.
4. Skrócenie prawego uchwytu z 250 do 201 klatek. Wydłużenie przez następne ujęcie zatrzymało się na 250. Przesunięcie pełnego bloku w sąsiada nie zmieniło pozycji.
5. Przesunięcie INTRO z 90000 na 90050 klatek, potwierdzone w kopii odzyskiwania.
6. Whole setlist: oddzielne grupy Opening i Song 02 na wspólnej osi TC.
7. Wczytany plik C0003.mp4: odczytana długość 3914,36 s, obraz w inspektorze, nazwa i zakres na torze VIDEO oraz wyciszenie.
8. Minimalizację głównego okna, potwierdzoną zdarzeniem `NSWindow.didMiniaturizeNotification` i wpisem w dzienniku. Przycisk używa właściwego okna, także gdy nie jest oknem aktywnym.
9. Widoczność paneli statusu miksera i LTC oraz wykrycie SSL 2+ Mk II.

Kopie projektów z sesji QA/Smoke zachowano w `docs/qa-sessions/`. Podręczniki PL i EN mają po 10 stron, zostały wyrenderowane i obejrzane. Są dołączone do aplikacji i dostępne z menu Documentation.

## Granice wyniku

Nie wykonano jeszcze fizycznego przełączania ATEM, odbioru generatora LTC, próby drugiej podłączonej karty Focusrite ani capture UltraStudio. Dokładność jednej klatki, zachowanie całego zestawu po utracie połączeń oraz dłuższa praca w sieci wymagają osobnej próby z `docs/ACCEPTANCE.md`. Lokalny HTTP/OSC był sprawdzony w poprzednim raporcie; nie zastępuje to odbioru wersji 0.2.0 na rzeczywistej sieci operatorów.
