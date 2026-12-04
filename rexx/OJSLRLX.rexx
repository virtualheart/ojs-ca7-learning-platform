/* REXX */
/*********************************************************************/
/* MODULE   : OJSLRLX */
/* PROJECT  : OpenJES Scheduler (OJS) */
/* FUNCTION : Run-history / audit-log browse screen - CA-7's LRLOG */
/*            concept. Reads the structured OPENJES.HISTORY dataset */
/*            (written by OJSLOG alongside the flat OPENJES.LOG) an */
/*            displays it newest-event-first, with filtering. */
/* */
/*            Read-only by design - unlike the job monitor screen, */
/*            there is nothing to DO to a history line, only to loo */
/*            at it, so this exec has no line commands at all. */
/* */
/*            PRIMARY commands (typed on COMMAND ===>): */
/*              LH                  - show all history (clear filte */
/*              LH,JOB=jobname      - show only that job's events */
/*              LH,EVENT=code       - show only that event type */
/*              LH,DATE=yyyymmdd    - show only that date's events */
/*            (Exactly one filter attribute at a time, matching the */
/*            job monitor screen's LQ command - not combinable.) */
/*********************************************************************/

  ADDRESS ISPEXEC
  "CONTROL ERRORS RETURN"
  TBL = 'OJSLTBL'

  /*-- read the structured history, newest-first --*/
  ADDRESS TSO "ALLOC F(LRHDD) DSN(OPENJES.HISTORY) SHR REUSE"
  ADDRESS TSO "EXECIO * DISKR LRHDD (STEM LH. FINIS"
  ADDRESS TSO "FREE F(LRHDD)"

  ALLCNT = 0
  IF LH.0 > 0 THEN DO HX = LH.0 TO 1 BY -1
    HLINE = STRIP(LH.HX)
    IF HLINE = '' THEN ITERATE
    PARSE VAR HLINE H_DATE H_TIME H_JOB H_EVENT H_JESID H_RC H_DETAIL
    ALLCNT = ALLCNT + 1
    ALLDATE.ALLCNT   = H_DATE
    ALLTIME.ALLCNT   = H_TIME
    ALLJOB.ALLCNT    = TRANSLATE(H_JOB)
    ALLEVENT.ALLCNT  = TRANSLATE(H_EVENT)
    ALLJESID.ALLCNT  = H_JESID
    ALLRC.ALLCNT     = H_RC
    ALLDETAIL.ALLCNT = H_DETAIL
  END

  FILTMODE = ''
  FILTVAL  = ''
  FILTMSG  = 'ALL HISTORY ('ALLCNT 'EVENTS)'

  ADDRESS ISPEXEC "LIBDEF ISPPLIB DATASET ID('OJS.PANELS') STACK"

  CALL BUILDTABLE

  DO FOREVER
    ADDRESS ISPEXEC "TBTOP" TBL
    ADDRESS ISPEXEC "TBDISPL" TBL "PANEL(OJSLRLP)"
    LXRC = RC
    CMD = TRANSLATE(STRIP(ZCMD))
    ZCMD = ''

    IF LXRC > 4 THEN LEAVE            /* PF3/END                     */

    IF CMD = 'LH' | LEFT(CMD,3) = 'LH,' | LEFT(CMD,3) = 'LH ' THEN
      CALL HANDLELH CMD
  END

  ADDRESS ISPEXEC "LIBDEF ISPPLIB"
  ADDRESS ISPEXEC "TBEND" TBL

EXIT 0

/*================================================================= */
/* BUILDTABLE - (RE)CREATE OJSLTBL FROM THE ALL* ARRAYS, APPLYING T */
/*              CURRENT FILTMODE/FILTVAL */
/*================================================================= */
BUILDTABLE:
  "TBQUERY" TBL
  IF RC = 0 THEN ADDRESS ISPEXEC "TBEND" TBL

  ADDRESS ISPEXEC "TBCREATE" TBL "NAMES(JDATE JTIME JOBNAME JEVENT,
      JJESID JRC JDETAIL) NOWRITE"

  DO AX = 1 TO ALLCNT
    MATCH = 1
    IF FILTMODE = 'JOB' THEN
      MATCH = (ALLJOB.AX = FILTVAL)
    ELSE IF FILTMODE = 'EVENT' THEN
      MATCH = (ALLEVENT.AX = FILTVAL)
    ELSE IF FILTMODE = 'DATE' THEN
      MATCH = (ALLDATE.AX = FILTVAL)

    IF MATCH THEN DO
      JDATE   = ALLDATE.AX
      JTIME   = ALLTIME.AX
      JOBNAME = ALLJOB.AX
      JEVENT  = ALLEVENT.AX
      JJESID  = ALLJESID.AX
      JRC     = ALLRC.AX
      JDETAIL = ALLDETAIL.AX
      ADDRESS ISPEXEC "TBADD" TBL
    END
  END
RETURN

/*================================================================= */
/* HANDLELH - PARSE AND APPLY AN "LH" PRIMARY COMMAND */
/*================================================================= */
HANDLELH:
  PARSE ARG LHCMD
  LHCMD2 = TRANSLATE(LHCMD, ' ', ',')
  PARSE VAR LHCMD2 . QUAL .
  QUAL = TRANSLATE(STRIP(QUAL))

  IF QUAL = '' THEN DO
    FILTMODE = ''; FILTVAL = ''
    FILTMSG = 'ALL HISTORY ('ALLCNT 'EVENTS)'
  END
  ELSE IF LEFT(QUAL,4) = 'JOB=' THEN DO
    FILTVAL = SUBSTR(QUAL,5)
    FILTMODE = 'JOB'; FILTMSG = 'JOB='FILTVAL
  END
  ELSE IF LEFT(QUAL,6) = 'EVENT=' THEN DO
    FILTVAL = SUBSTR(QUAL,7)
    FILTMODE = 'EVENT'; FILTMSG = 'EVENT='FILTVAL
  END
  ELSE IF LEFT(QUAL,5) = 'DATE=' THEN DO
    FILTVAL = SUBSTR(QUAL,6)
    FILTMODE = 'DATE'; FILTMSG = 'DATE='FILTVAL
  END
  ELSE DO
    FILTMODE = 'JOB'; FILTVAL = QUAL; FILTMSG = 'JOB='FILTVAL
  END

  CALL BUILDTABLE
RETURN

