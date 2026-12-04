/* REXX */
/*********************************************************************/
/* MODULE   : OJSRERUN */
/* PROJECT  : OpenJES Scheduler (OJS) */
/* FUNCTION : CA-7 "RERUN"/requeue equivalent - override a job's */
/*            current run status (COMPLETE, FAILED, or CANCELLED) */
/*            and submit it immediately, optionally queuing it to */
/*            execute N times in a row before its dependents are */
/*            allowed to fire (OJSCHED decrements the count on each */
/*            successful completion; see REQCNT handling there). */
/* */
/*            External function - called as: */
/*              OJSRERUN(jobname [,count]) */
/*            count defaults to 1 if omitted, blank, or not a */
/*            positive whole number. */
/* */
/* RETURNS  : "rc jesid"  (same convention as OJSSUB) */
/*            rc = 8 if the job name was not found in the control */
/*            table at all. */
/*********************************************************************/

  ARG RJNAME, RCOUNT
  RJNAME = TRANSLATE(STRIP(RJNAME))
  RCOUNT = STRIP(RCOUNT)
  IF RCOUNT = '' THEN RCOUNT = 1
  IF DATATYPE(RCOUNT,'W') = 0 THEN RCOUNT = 1
  IF RCOUNT < 1 THEN RCOUNT = 1

  /*-- look up DSN/MEMBER for this job in the control table --*/
  ADDRESS TSO "ALLOC F(RRCDD) DSN(OPENJES.CONTROL) SHR REUSE"
  ADDRESS TSO "EXECIO * DISKR RRCDD (STEM RC. FINIS"
  ADDRESS TSO "FREE F(RRCDD)"

  DDSN = ''; DMEM = ''; FOUNDJOB = 0
  INBLOCK = 0
  DO RX = 1 TO RC.0
    RLINE = STRIP(RC.RX)
    IF RLINE = '' | LEFT(RLINE,1) = '*' THEN ITERATE
    EQP = POS('=',RLINE)
    IF EQP = 0 THEN ITERATE
    RKEY = TRANSLATE(STRIP(SUBSTR(RLINE,1,EQP-1)))
    RVAL = STRIP(SUBSTR(RLINE,EQP+1))
    IF RKEY = 'JOB' THEN DO
      INBLOCK = (TRANSLATE(RVAL) = RJNAME)
      IF INBLOCK THEN FOUNDJOB = 1
    END
    ELSE IF INBLOCK THEN DO
      IF RKEY = 'DSN'    THEN DDSN = RVAL
      IF RKEY = 'MEMBER' THEN DMEM = TRANSLATE(RVAL)
    END
  END
  IF FOUNDJOB = 0 THEN RETURN '8 '

  IF DDSN = '' THEN DDSN = 'USER.JCL'
  IF DMEM = '' THEN DMEM = RJNAME

  NOWSTAMP = TIME('N')
  NOWHHMM  = SUBSTR(NOWSTAMP,1,2) || SUBSTR(NOWSTAMP,4,2)

  SUBRESULT = OJSSUB(RJNAME, DDSN, DMEM)
  PARSE VAR SUBRESULT SUBRC JESID
  IF JESID = '' THEN JESID = '-'

  IF SUBRC = 0 THEN DO
    CALL UPDATESTATE
    CALL OJSLOG RJNAME, 'RERUN', JESID, ,
                'OVERRIDE - QUEUED FOR' RCOUNT 'RUN(S)'
  END
  ELSE
    CALL OJSLOG RJNAME, 'RERUNFAIL', , SUBRC, ''

RETURN SUBRC JESID

/*================================================================= */
/* UPDATESTATE - OVERRIDE THE STATE ROW REGARDLESS OF ITS OLD VALUE */
/*================================================================= */
UPDATESTATE:
  ADDRESS TSO "ALLOC F(RRSDD) DSN(OPENJES.STATE) SHR REUSE"
  ADDRESS TSO "EXECIO * DISKR RRSDD (STEM RS. FINIS"

  REMAINING = RCOUNT - 1
  HIT = 0
  DO SX = 1 TO RS.0
    PARSE VAR RS.SX S_NAME .
    IF TRANSLATE(S_NAME) = RJNAME THEN DO
      RS.SX = RJNAME 'RUNNING 0 0' JESID DATE('S') NOWHHMM REMAINING,
              'DEMAND'
      HIT = 1
      LEAVE
    END
  END
  IF HIT = 0 THEN DO
    RS.0 = RS.0 + 1
    OJSIDX = RS.0
    RS.OJSIDX = RJNAME 'RUNNING 0 0' JESID DATE('S') NOWHHMM REMAINING,
              'DEMAND'
  END

  ADDRESS TSO "EXECIO" RS.0 "DISKW RRSDD (STEM RS. FINIS"
  ADDRESS TSO "FREE F(RRSDD)"
RETURN

