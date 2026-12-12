identification division.
program-id. cobolify.

environment division.
configuration section.
special-names.
    crt status is ws-key.
input-output section.
file-control.
    select state-file assign to dynamic ws-state-path
        organization is line sequential
        file status is ws-file-status.
    select library-file assign to dynamic ws-library-path
        organization is line sequential
        file status is ws-library-status.

data division.
file section.
fd state-file.
01 state-line pic x(512).
fd library-file.
01 library-line pic x(512).

working-storage section.
01 ws-key          pic 9(4) value 0.
01 ws-command      pic x value space.
01 ws-exit         pic 9 value 0.
01 ws-session      pic x(50) value 'CONNECTING'.
01 ws-track        pic x(60) value '-'.
01 ws-artist       pic x(60) value '-'.
01 ws-album        pic x(60) value '-'.
01 ws-status       pic x(20) value 'UNKNOWN'.
01 ws-message      pic x(64) value 'SYSTEM READY.'.
01 ws-divider      pic x(74) value all '-'.
01 ws-action       pic x(16) value 'refresh'.
01 ws-shell        pic x(128).
01 ws-shell-z      pic x(129).
01 ws-result       binary-long.
01 ws-state-dir    pic x(1024).
01 ws-library-path pic x(1200).
01 ws-library-status pic xx.
01 ws-mode         pic x(10) value 'playlists'.
01 ws-heading      pic x(74) value 'YOUR PLAYLISTS'.
01 ws-list-message pic x(74) value 'LOADING LIBRARY...'.
01 ws-query        pic x(60) value spaces.
01 ws-query-input  pic x(60) value spaces.
01 ws-offset       pic 9(4) value 0.
01 ws-page         pic 9999 value 1.
01 ws-count        pic 9 value 0.
01 ws-more         pic 9 value 0.
01 ws-selection    pic 9 value 0.
01 ws-list-index   binary-long.
01 ws-list.
   02 ws-row pic x(70) occurs 6 times.
01 ws-state-path   pic x(1200).
01 ws-file-status  pic xx.
01 ws-progress-ms  pic 9(12) value 0.
01 ws-duration-ms  pic 9(12) value 0.
01 ws-progress-ok  pic 9 value 0.
01 ws-percent      pic 999 value 0.
01 ws-percent-edit pic ZZ9.
01 ws-percent-text pic x(3) value ' --'.
01 ws-filled       binary-long value 0.
01 ws-i            binary-long.
01 ws-bar          pic x(40) value all '-'.
01 ws-clock        pic x(19) value '--:-- / --:--'.
01 ws-elapsed-min  pic ZZZ9.
01 ws-elapsed-sec  pic 99.
01 ws-total-min    pic ZZZ9.
01 ws-total-sec    pic 99.
01 ws-seconds      pic 9(12).

screen section.
01 clear-screen.
    05 blank screen.
01 main-screen
    foreground-color 2 background-color 0.
    05 line 1 column 3 value 'C O B O L I F Y  /  SPOTIFY' highlight.
    05 line 1 column 65 value 'V0.5.1'.
    05 line 2 column 3 pic x(74) from ws-divider.
    05 line 3 column 3 value 'SESSION :'.
    05 line 3 column 14 pic x(50) from ws-session.
    05 line 4 column 3 value 'TRACK   :'.
    05 line 4 column 14 pic x(60) from ws-track highlight.
    05 line 5 column 3 value 'ARTIST  :'.
    05 line 5 column 14 pic x(60) from ws-artist.
    05 line 6 column 3 value 'ALBUM   :'.
    05 line 6 column 14 pic x(60) from ws-album.
    05 line 7 column 3 value 'STATUS  :'.
    05 line 7 column 14 pic x(20) from ws-status highlight.
    05 line 8 column 3 value 'PROGRESS:'.
    05 line 8 column 13 value '['.
    05 line 8 column 14 pic x(40) from ws-bar highlight.
    05 line 8 column 54 value ']'.
    05 line 8 column 56 pic x(3) from ws-percent-text.
    05 line 8 column 59 value '%'.
    05 line 8 column 61 pic x(19) from ws-clock.
    05 line 9 column 3 pic x(74) from ws-divider.
    05 line 10 column 3 pic x(64) from ws-heading highlight.
    05 line 10 column 68 value 'PG'.
    05 line 10 column 71 pic 9999 from ws-page.
    05 line 11 column 3 pic x(74) from ws-list-message.
    05 line 12 column 3 value '1.'.
    05 line 12 column 7 pic x(70) from ws-row(1).
    05 line 13 column 3 value '2.'.
    05 line 13 column 7 pic x(70) from ws-row(2).
    05 line 14 column 3 value '3.'.
    05 line 14 column 7 pic x(70) from ws-row(3).
    05 line 15 column 3 value '4.'.
    05 line 15 column 7 pic x(70) from ws-row(4).
    05 line 16 column 3 value '5.'.
    05 line 16 column 7 pic x(70) from ws-row(5).
    05 line 17 column 3 value '6.'.
    05 line 17 column 7 pic x(70) from ws-row(6).
    05 line 18 column 3 pic x(74) from ws-divider.
    05 line 19 column 3 value 'MSG:'.
    05 line 19 column 8 pic x(64) from ws-message.
    05 line 20 column 3 value 'F1/P PLAY  F2/U PAUSE  F3/N NEXT  F4/B PREV  F5/R REFRESH'.
    05 line 21 column 3 value 'F6/L PLAYLISTS  F7/S SEARCH  F8/+ PAGE+  F9/- PAGE-  F10/Q EXIT'.
    05 line 22 column 3 value 'F11/D DEVICES | 1-6 SELECT | SPOTIFY: open.spotify.com'.
    05 line 24 column 3 value 'COMMAND ===>'.
01 command-screen
    foreground-color 2 background-color 0.
    05 line 24 column 17 pic x using ws-command.
01 search-screen
    foreground-color 2 background-color 0.
    05 line 2 column 3 value 'C O B O L I F Y / SEARCH SPOTIFY' highlight.
    05 line 3 column 3 pic x(74) from ws-divider.
    05 line 5 column 3 value 'TRACK TITLE OR ARTIST:'.
    05 line 7 column 3 pic x(60) using ws-query-input.
    05 line 9 column 3 value 'ENTER = SEARCH   F10 = CANCEL'.

procedure division.
main-program.
    accept ws-state-dir from environment 'COBOLIFY_SESSION_DIR'
        on exception move spaces to ws-state-dir
    end-accept
    if ws-state-dir = spaces
        display 'ERROR: START WITH bash run.sh.'
        move 1 to return-code
        stop run
    end-if
    move spaces to ws-state-path ws-library-path
    string function trim(ws-state-dir) '/player-state.txt'
        into ws-state-path
    end-string
    string function trim(ws-state-dir) '/library-state.txt'
        into ws-library-path
    end-string
    perform api-request
    perform library-request
    display clear-screen
    perform until ws-exit = 1
        move space to ws-command
        move 0 to ws-key
        display main-screen
        accept command-screen with timeout 5
            on exception continue
        end-accept
        if ws-key = 8001
            if ws-session(1:6) = 'ONLINE'
                move 'refresh' to ws-action
                perform api-request
            end-if
            move space to ws-command
        end-if
        evaluate ws-key
            when 1001 move 'P' to ws-command
            when 1002 move 'U' to ws-command
            when 1003 move 'N' to ws-command
            when 1004 move 'B' to ws-command
            when 1005 move 'R' to ws-command
            when 1006 move 'L' to ws-command
            when 1007 move 'S' to ws-command
            when 1008 move '+' to ws-command
            when 1009 move '-' to ws-command
            when 1010 move 'Q' to ws-command
            when 1011 move 'D' to ws-command
            when 0 continue
            when other move space to ws-command
        end-evaluate
        move function upper-case(ws-command) to ws-command
        evaluate ws-command
            when 'P'
                move 'play' to ws-action
                perform api-request
            when 'U'
                move 'pause' to ws-action
                perform api-request
            when 'N'
                move 'next' to ws-action
                perform api-request
            when 'B'
                move 'previous' to ws-action
                perform api-request
            when 'R'
                move 'refresh' to ws-action
                perform api-request
                perform library-request
            when 'L'
                move 'playlists' to ws-mode
                move 0 to ws-offset
                perform library-request
            when 'D'
                move 'devices' to ws-mode
                move 0 to ws-offset
                perform library-request
            when 'S'
                perform ask-search
            when '+'
                if ws-more = 1 and ws-offset < 9994
                    add 6 to ws-offset
                    perform library-request
                end-if
            when '-'
                if ws-offset >= 6
                    subtract 6 from ws-offset
                    perform library-request
                end-if
            when 'Q' when '0'
                move 1 to ws-exit
            when '1' thru '6'
                compute ws-selection = function numval(ws-command)
                if ws-selection <= ws-count
                    set environment 'COBOLIFY_SELECTION' to ws-selection
                    move 'play-selection' to ws-action
                    perform api-request
                    if ws-mode = 'devices'
                        perform library-request
                    end-if
                else
                    move 'NO ITEM AT THIS POSITION.' to ws-message
                end-if
            when space continue
            when other move 'INVALID COMMAND.' to ws-message
        end-evaluate
    end-perform
    move 0 to return-code
    stop run.

ask-search.
    move ws-query to ws-query-input
    move 0 to ws-key
    display clear-screen
    display search-screen
    accept search-screen
        on exception continue
    end-accept
    if ws-key = 0 and ws-query-input not = spaces
        move ws-query-input to ws-query
        move 'search' to ws-mode
        move 0 to ws-offset
        perform library-request
        move 'refresh' to ws-action
        perform api-request
    end-if
    display clear-screen.

library-request.
    move spaces to ws-list
    move 0 to ws-count ws-more
    compute ws-page = function integer(ws-offset / 6) + 1
    if ws-mode = 'search'
        move spaces to ws-heading
        string 'SEARCH: ' function trim(ws-query) into ws-heading end-string
    else
        if ws-mode = 'devices'
            move 'SELECT PLAYBACK DEVICE' to ws-heading
        else
            move 'YOUR PLAYLISTS' to ws-heading
        end-if
    end-if
    evaluate ws-mode
        when 'search'
            set environment 'COBOLIFY_MODE' to 'search'
        when 'devices'
            set environment 'COBOLIFY_MODE' to 'devices'
        when other
            set environment 'COBOLIFY_MODE' to 'playlists'
    end-evaluate
    set environment 'COBOLIFY_QUERY' to ws-query
    set environment 'COBOLIFY_OFFSET' to ws-offset
    move 'bash ./spotify-control.sh library </dev/null >/dev/null 2>&1'
        to ws-shell
    perform execute-shell
    if ws-result not = 0
        move 'LOCAL LIBRARY ERROR.' to ws-list-message
        exit paragraph
    end-if
    open input library-file
    if ws-library-status not = '00'
        move 'CANNOT READ LIBRARY STATE.' to ws-list-message
        exit paragraph
    end-if
    read library-file at end move spaces to library-line end-read
    move library-line to ws-list-message
    read library-file at end move spaces to library-line end-read
    if library-line(1:1) = '1' move 1 to ws-more end-if
    read library-file at end move spaces to library-line end-read
    if library-line(1:1) is numeric
        compute ws-count = function numval(library-line(1:1))
        if ws-count > 6 move 0 to ws-count end-if
    end-if
    perform varying ws-list-index from 1 by 1 until ws-list-index > ws-count
        read library-file at end move spaces to library-line end-read
        move library-line to ws-row(ws-list-index)
    end-perform
    close library-file.

api-request.
    perform reset-progress
    move spaces to ws-shell
    string 'bash ./spotify-control.sh ' function trim(ws-action)
        ' </dev/null >/dev/null 2>&1' into ws-shell
    end-string
    perform execute-shell
    if ws-result not = 0
        move 'LOCAL ERROR' to ws-session
        move '-' to ws-track ws-artist ws-album
        move 'UNKNOWN' to ws-status
        move 'CHECK spotify-control.sh / soloist / jq.' to ws-message
    else
        perform load-state
    end-if.

execute-shell.
    move low-values to ws-shell-z
    string function trim(ws-shell) x"00" into ws-shell-z
    end-string
    call static "cobolify_exec" using by reference ws-shell-z
        returning ws-result
    end-call.

load-state.
    open input state-file
    if ws-file-status not = '00'
        move 'LOCAL ERROR' to ws-session
        move 'CANNOT READ PLAYER STATE.' to ws-message
        exit paragraph
    end-if
    read state-file at end move spaces to state-line end-read
    move state-line to ws-session
    read state-file at end move spaces to state-line end-read
    move state-line to ws-track
    read state-file at end move spaces to state-line end-read
    move state-line to ws-artist
    read state-file at end move spaces to state-line end-read
    move state-line to ws-album
    read state-file at end move spaces to state-line end-read
    move state-line to ws-status
    read state-file at end move spaces to state-line end-read
    move state-line to ws-message
    read state-file at end move spaces to state-line end-read
    if function trim(state-line) is numeric
        compute ws-progress-ms = function numval(state-line)
        move 1 to ws-progress-ok
    end-if
    read state-file at end move spaces to state-line end-read
    if function trim(state-line) is numeric
        compute ws-duration-ms = function numval(state-line)
    end-if
    close state-file
    perform update-progress.

reset-progress.
    move 0 to ws-progress-ms ws-duration-ms ws-progress-ok
    move all '-' to ws-bar
    move ' --' to ws-percent-text
    move '--:-- / --:--' to ws-clock.

update-progress.
    if ws-progress-ok not = 1 or ws-duration-ms = 0
        exit paragraph
    end-if
    if ws-progress-ms > ws-duration-ms
        move ws-duration-ms to ws-progress-ms
    end-if
    compute ws-percent = ws-progress-ms * 100 / ws-duration-ms
    compute ws-filled = ws-progress-ms * 40 / ws-duration-ms
    move ws-percent to ws-percent-edit
    move ws-percent-edit to ws-percent-text
    perform varying ws-i from 1 by 1 until ws-i > ws-filled
        move '#' to ws-bar(ws-i:1)
    end-perform
    compute ws-seconds = ws-progress-ms / 1000
    compute ws-elapsed-min = function integer(ws-seconds / 60)
    compute ws-elapsed-sec = function mod(ws-seconds, 60)
    compute ws-seconds = ws-duration-ms / 1000
    compute ws-total-min = function integer(ws-seconds / 60)
    compute ws-total-sec = function mod(ws-seconds, 60)
    move spaces to ws-clock
    string function trim(ws-elapsed-min) ':' ws-elapsed-sec
        ' / ' function trim(ws-total-min) ':' ws-total-sec
        into ws-clock
    end-string.
