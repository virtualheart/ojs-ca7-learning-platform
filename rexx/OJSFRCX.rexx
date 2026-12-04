/* REXX */
/*********************************************************************/
/* MODULE   : OJSFRCX */
/* PROJECT  : OpenJES Scheduler (OJS) */
/* FUNCTION : Forecast - a real, confirmed CA-7 feature (see */
/*            doc/CA7-FIDELITY.md): a multi-day-ahead report of wha */
/*            will run and when, for capacity planning. Distinct */
/*            from SSCN/SCAN's short lookahead window - this looks */
/*            days ahead, not minutes, and covers every AUTO job's */
/*            whole calendar window rather than just what's imminen */
/* */
/*            Read-only, like the run-history and job-flow screens */
/*            there's nothing to DO to a forecast line, only look a */
/*            it. */
/* */
/*            Reuses OJSCYC/OJSCAL's OWN cycle-matching logic again */
/*            an EXPLICIT future date (both were extended with an */
/*            optional sixth/second ASOF parameter for exactly this */
/*            rather than this screen carrying yet another independ */
/*            reimplementation of calendar matching).               */
/* */
/*            PRIMARY commands (typed on COMMAND ===>):              */
/*              FRC             - forecast the default 7-day window */
/*              FRC,DAYS=n      - forecast n days ahead instead (1- */
/* */
/*            Only jobs with a CYCLE= and/or TIME= are forecastable */
/*            at all - a job triggered purely by WAITFOR=/ */
/*            WAITFORANY=/WAITFORDS=, with neither, has no calendar */
/*            basis to project forward from. A forecastable job tha */
/*            ALSO carries one of those conditions still shows up */
/*            (the calendar portion is real information), annotated */
/*            to make clear the calendar match alone doesn't */
/*            guarantee it actually fires that day. */
/*********************************************************************/

  ADDRESS ISPEXEC
  "CONTROL ERRORS RETURN"
  TBL = 'OJSRTBL'

  ADDRESS TSO "ALLOC F(FRCDD) DSN(OPENJES.CONTROL) SHR REUSE"
  ADDRESS TSO "EXECIO * DISKR FRCDD (STEM FRC. FINIS"
  ADDRESS TSO "FREE F(FRCDD)"

  CN = 0
  DO FX = 1 TO FRC.0
    FLINE = STRIP(FRC.FX)
    IF FLINE = '' | LEFT(FLINE,1) = '*' THEN ITERATE
    EQP = POS('=',FLINE)
    IF EQP = 0 THEN ITERATE
    FKEY = TRANSLATE(STRIP(SUBSTR(FLINE,1,EQP-1)))
    FVAL = STRIP(SUBSTR(FLINE,EQP+1))
    IF FKEY = 'JOB' THEN DO
      CN = CN + 1
      CNAME.CN = TRANSLATE(FVAL)
      CTIME.CN = ''; CCYCLE.CN = ''; CDAYS.CN = ''; CDOM.CN = ''
      CMONTHS.CN = ''; CDATES.CN = ''; CWAIT.CN = ''; CWAITANY.CN = ''
      CWAITDS.CN = ''; CCTLST.CN = 'ACTIVE'
    END
    ELSE IF CN > 0 THEN DO
      IF FKEY = 'TIME'      THEN CTIME.CN    = FVAL
      IF FKEY = 'CYCLE'     THEN CCYCLE.CN   = TRANSLATE(FVAL)
      IF FKEY = 'DAYS'      THEN CDAYS.CN    = TRANSLATE(FVAL)
      IF FKEY = 'DOM'       THEN CDOM.CN     = TRANSLATE(FVAL)
      IF FKEY = 'MONTHS'    THEN CMONTHS.CN  = TRANSLATE(FVAL)
      IF FKEY = 'DATES'     THEN CDATES.CN   = FVAL
      IF FKEY = 'WAITFOR'   THEN CWAIT.CN    = TRANSLATE(FVAL)
      IF FKEY = 'WAITFORANY' THEN CWAITANY.CN = TRANSLATE(FVAL)
      IF FKEY = 'WAITFORDS' THEN CWAITDS.CN  = FVAL
      IF FKEY = 'STATUS'    THEN CCTLST.CN   = TRANSLATE(FVAL)
    END
  END

  DAYSAHEAD = 7
  FILTMSG = 'NEXT' DAYSAHEAD 'DAYS'

  ADDRESS ISPEXEC "LIBDEF ISPPLIB DATASET ID('OJS.PANELS') STACK"

  CALL BUILDFORECAST

  DO FOREVER
    ADDRESS ISPEXEC "TBTOP" TBL
    ADDRESS ISPEXEC "TBDISPL" TBL "PANEL(OJSFRCP)"
    FRRC = RC
    CMD = TRANSLATE(STRIP(ZCMD))
    ZCMD = ''

    IF FRRC > 4 THEN LEAVE            /* PF3/END                     */

    IF CMD = 'FRC' | LEFT(CMD,4) = 'FRC,' | LEFT(CMD,4) = 'FRC ' THEN
      CALL HANDLEFRC CMD
  END

  ADDRESS ISPEXEC "LIBDEF ISPPLIB"
  ADDRESS ISPEXEC "TBEND" TBL

EXIT 0

/*================================================================= */
/* HANDLEFRC - PARSE AND APPLY AN "FRC" PRIMARY COMMAND */
/*================================================================= */
HANDLEFRC:
  PARSE ARG FRCMD
  FRCMD2 = TRANSLATE(FRCMD, ' ', ',')
  PARSE VAR FRCMD2 . QUAL .
  QUAL = TRANSLATE(STRIP(QUAL))

  IF QUAL <> '' & LEFT(QUAL,5) = 'DAYS=' THEN DO
    REQDAYS = STRIP(SUBSTR(QUAL,6))
    IF DATATYPE(REQDAYS,'W') & REQDAYS > 0 & REQDAYS <= 31 THEN
      DAYSAHEAD = REQDAYS
  END

  FILTMSG = 'NEXT' DAYSAHEAD 'DAYS'
  CALL BUILDFORECAST
RETURN

/*================================================================= */
/* BUILDFORECAST - (RE)CREATE OJSRTBL, PROJECTING EVERY FORECASTABL */
/*   JOB'S OJSCYC/OJSCAL ELIGIBILITY FORWARD OVER DAYSAHEAD DAYS, */
/*   TODAY (DAY 0) THROUGH DAYSAHEAD-1 DAYS OUT. WITHIN EACH DATE, */
/*   ROWS ARE INSERTION-SORTED BY TIME (BLANK-TIME JOBS LAST) SINCE */
/*   THE JOB COUNT IS SMALL ENOUGH THAT A SIMPLE SORT IS PLENTY. */
/*================================================================= */
BUILDFORECAST:
  ADDRESS ISPEXEC "TBQUERY" TBL
  IF RC = 0 THEN ADDRESS ISPEXEC "TBEND" TBL
  ADDRESS ISPEXEC "TBCREATE" TBL "NAMES(FDATE FDOW FJOB FTIME FNOTE)",
                  "NOWRITE"

  TODAYBASE = DATE('B')

  DO DX = 0 TO DAYSAHEAD - 1
    CANDATE = DATE('S', TODAYBASE + DX, 'B')
    CANDOW  = OJSCAL('DOW', CANDATE)

    RN = 0
    DO CX = 1 TO CN
      IF CCTLST.CX = 'CANCELLED' THEN ITERATE
      /* not forecastable */
      IF CCYCLE.CX = '' & CTIME.CX = '' THEN ITERATE

      ELIGIBLE = OJSCYC(CCYCLE.CX, CDAYS.CX, CDOM.CX, CMONTHS.CX,,
                        CDATES.CX, CANDATE)
      IF ELIGIBLE = 0 THEN ITERATE

      NOTE = ''
      IF CCTLST.CX = 'HELD' THEN NOTE = '(CURRENTLY HELD)'
      IF CWAIT.CX <> '' | CWAITANY.CX <> '' | CWAITDS.CX <> '' THEN DO
        IF NOTE <> '' THEN NOTE = NOTE' '
        NOTE = NOTE'(ALSO REQUIRES CONDITIONS - SEE RQMTS)'
      END

      /*-- insertion point: keep this date's rows time-ordered, bla */
      /*-- times last, without needing a general-purpose sort routi */
      INSPOS = RN + 1
      DO IX = 1 TO RN
        THISKEY = CTIME.CX;  IF THISKEY = '' THEN THISKEY = '9999'
        OTHERKEY = RJTIME.IX; IF OTHERKEY = '' THEN OTHERKEY = '9999'
        IF THISKEY < OTHERKEY THEN DO
          INSPOS = IX
          LEAVE
        END
      END
      DO IX = RN TO INSPOS BY -1
        NI = IX + 1
        RJTIME.NI = RJTIME.IX
        RJNAME.NI = RJNAME.IX
        RJNOTE.NI = RJNOTE.IX
      END
      RJTIME.INSPOS = CTIME.CX
      RJNAME.INSPOS = CNAME.CX
      RJNOTE.INSPOS = NOTE
      RN = RN + 1
    END

    DO IX = 1 TO RN
      FDATE = CANDATE
      FDOW  = CANDOW
      FJOB  = RJNAME.IX
      FTIME = RJTIME.IX
      FNOTE = RJNOTE.IX
      ADDRESS ISPEXEC "TBADD" TBL
    END
  END
RETURN

