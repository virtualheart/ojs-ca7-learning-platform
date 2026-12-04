/* REXX */
/*********************************************************************/
/* MODULE   : OJSLOG */
/* PROJECT  : OpenJES Scheduler (OJS) */
/* FUNCTION : Dual-purpose logger. */
/*            1. OPENJES.LOG     - flat, human-readable audit trail */
/*               unchanged in spirit from every prior release. */
/*            2. OPENJES.HISTORY - structured run-history record, */
/*               one line per event, browsable via the new CA-7 */
/*               LRLOG-style screen (OJSLRLX/OJSLRLP) instead of */
/*               having to read free text. */
/* */
/*            External function/subroutine - called as: */
/*              CALL OJSLOG jobname, event, jesid, rc, detail */
/*            (comma-separated - this is a signature change from th */
/*            prior single-blob-of-text calling convention). jesid/ */
/*            may be blank (stored as '-'); detail is free text and */
/*            may itself contain spaces since it is always the last */
/*            field written. */
/* */
/*            EVENT is a short code, e.g.: SUBMIT, COMPLETE, FAIL, */
/*            ABEND, RETRY, EXHAUST, DEMAND, HOLD, RELEASE, CANCEL, */
/*            RERUN, RRTOP, FORCE, EXPIRE, ERROR. Not enforced as a */
/*            strict enumeration - free text works, but the LRLOG */
/*            screen's event filter matches on whatever you pass */
/*            here, so keeping it short and consistent is worth doi */
/*********************************************************************/

  PARSE ARG LJOB, LEVENT, LJESID, LRC, LDETAIL

  LJOB    = STRIP(LJOB);    IF LJOB    = '' THEN LJOB    = '*SYSTEM'
  LEVENT  = STRIP(LEVENT);  IF LEVENT  = '' THEN LEVENT  = 'INFO'
  LJESID  = STRIP(LJESID);  IF LJESID  = '' THEN LJESID  = '-'
  LRC     = STRIP(LRC);     IF LRC     = '' THEN LRC     = '-'
  LDETAIL = STRIP(LDETAIL)

  NOWTIME = TIME('N')
  NOWHHMM = SUBSTR(NOWTIME,1,2) || SUBSTR(NOWTIME,4,2)
  TODAY   = DATE('S')

  /*-- flat, human-readable line (OPENJES.LOG) --*/
  FLATLINE = NOWHHMM LJOB LEVENT
  IF LJESID  <> '-' THEN FLATLINE = FLATLINE LJESID
  IF LRC     <> '-' THEN FLATLINE = FLATLINE 'RC='LRC
  IF LDETAIL <> ''  THEN FLATLINE = FLATLINE LDETAIL

  FLATLINE = LEFT(FLATLINE,80)
  IF SYSDSN('OPENJES.LOG') <> 'OK' THEN
    ADDRESS TSO "ALLOC F(LOGDD) DSN(OPENJES.LOG) NEW CATALOG",
      "SPACE(10,10) TRACKS LRECL(80) RECFM(F B) DSORG(PS)"
  ELSE
    ADDRESS TSO "ALLOC F(LOGDD) DSN(OPENJES.LOG) MOD REUSE"
  LOG.1 = FLATLINE
  ADDRESS TSO "EXECIO 1 DISKW LOGDD (STEM LOG. FINIS"
  ADDRESS TSO "FREE F(LOGDD)"

  /*-- structured line (OPENJES.HISTORY) --*/
  HISTLINE = TODAY NOWHHMM LJOB LEVENT LJESID LRC
  IF LDETAIL <> '' THEN HISTLINE = HISTLINE LDETAIL

  HISTLINE = LEFT(HISTLINE,80)
  IF SYSDSN('OPENJES.HISTORY') <> 'OK' THEN
    ADDRESS TSO "ALLOC F(HISDD) DSN(OPENJES.HISTORY) NEW CATALOG",
      "SPACE(10,10) TRACKS LRECL(80) RECFM(F B) DSORG(PS)"
  ELSE
    ADDRESS TSO "ALLOC F(HISDD) DSN(OPENJES.HISTORY) MOD REUSE"
  HIS.1 = HISTLINE
  ADDRESS TSO "EXECIO 1 DISKW HISDD (STEM HIS. FINIS"
  ADDRESS TSO "FREE F(HISDD)"

RETURN 0

