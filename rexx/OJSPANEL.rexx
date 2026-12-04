/* REXX */
/*********************************************************************/
/* MODULE   : OJSPANEL */
/* PROJECT  : OpenJES Scheduler (OJS) */
/* FUNCTION : Top-level ISPF menu dispatcher, modeled after CA-7's */
/*            main function-select screen. Invoke from a TSO/ISPF    */
/*            option or from an ISPF SELECT service.                 */
/*********************************************************************/

  ADDRESS ISPEXEC
  "LIBDEF ISPPLIB DATASET ID('OJS.PANELS') STACK"

  OPT = ' '
  /* Full four-digit date; &ZDATE is only 7 display columns in the */
  /* panel text field, which truncated the last digit.             */
  OJSDAY = DATE('S')
  OJSDAY = SUBSTR(OJSDAY,1,4)'/'SUBSTR(OJSDAY,5,2)'/'SUBSTR(OJSDAY,7,2)
  DO FOREVER
    "DISPLAY PANEL(OJSMENU)"
    IF RC > 4 THEN LEAVE                 /* PF3/END from the menu    */

    SELECT
      WHEN OPT = '1' THEN "SELECT CMD(%OJSJOBED)"
      WHEN OPT = '2' THEN "SELECT CMD(%OJSMONX)"
      WHEN OPT = '3' THEN CALL DOHOLDREL
      WHEN OPT = '4' THEN CALL DODEMAND
      WHEN OPT = '5' THEN "SELECT CMD(%OJSLRLX)"
      WHEN OPT = '6' THEN "SELECT CMD(%OJSFLOWX)"
      WHEN OPT = '7' THEN "SELECT CMD(%OJSDOCX)"
      WHEN OPT = '8' THEN "SELECT CMD(%OJSFRCX)"
      WHEN TRANSLATE(OPT) = 'X' THEN LEAVE
      OTHERWISE NOP
    END
  END

  "LIBDEF ISPPLIB"

EXIT 0

/*================================================================= */
/* DOHOLDREL - PROMPT FOR JOBNAME + ACTION [+ HOLD-UNTIL DATE] */
/*================================================================= */
DOHOLDREL:
  ADDRESS ISPEXEC "LIBDEF ISPPLIB DATASET ID('OJS.PANELS') STACK"
  HMSG = ' '
  DO FOREVER
    "DISPLAY PANEL(OJSHOLDP)"
    IF RC <> 0 THEN LEAVE
    HJOB  = TRANSLATE(STRIP(HJOB))
    HACT  = TRANSLATE(STRIP(HACT))
    HDATE = STRIP(HDATE)
    IF HJOB = '' & HACT = '' THEN LEAVE
    IF HJOB = '' THEN DO
      HMSG = 'ENTER A JOB NAME'
      ITERATE
    END
    IF HACT <> 'ACTIVE' & HACT <> 'HELD' & HACT <> 'CANCELLED' THEN DO
      HMSG = 'ACTION MUST BE ACTIVE, HELD, OR CANCELLED'
      ITERATE
    END
    RESULT = OJSHOLDR(HJOB, HACT, HDATE)
    IF RESULT = 1 THEN DO
      HMSG = HJOB 'SET TO' HACT
      IF HACT = 'HELD' & HDATE <> '' THEN
        HMSG = HJOB 'HELD UNTIL' HDATE
      HJOB = ''; HACT = ''; HDATE = ''
      "DISPLAY PANEL(OJSHOLDP)"
      LEAVE
    END
    HMSG = 'JOB NOT FOUND IN OPENJES.CONTROL'
  END
  ADDRESS ISPEXEC "LIBDEF ISPPLIB"
RETURN

/*================================================================= */
/* DODEMAND - PROMPT FOR JOBNAME, CALL OJSDEMND */
/*================================================================= */
DODEMAND:
  ADDRESS ISPEXEC "LIBDEF ISPPLIB DATASET ID('OJS.PANELS') STACK"
  HMSG = ' '
  DO FOREVER
    "DISPLAY PANEL(OJSDEMNP)"
    IF RC <> 0 THEN LEAVE
    DJOB = TRANSLATE(STRIP(DJOB))
    IF DJOB = '' THEN DO
      HMSG = 'ENTER A JOB NAME'
      ITERATE
    END
    RESULT = OJSDEMND(DJOB)
    PARSE VAR RESULT DRC DJESID
    IF DRC = 0 THEN DO
      HMSG = DJOB 'DEMANDED -' DJESID
      DJOB = ''
      "DISPLAY PANEL(OJSDEMNP)"
      LEAVE
    END
    HMSG = 'DEMAND FAILED - SEE OPENJES.LOG'
  END
  ADDRESS ISPEXEC "LIBDEF ISPPLIB"
RETURN
