/* REXX */
/*********************************************************************/
/* MODULE   : OJSRRTOP */
/* PROJECT  : OpenJES Scheduler (OJS) */
/* FUNCTION : CA-7 "rerun from top" equivalent - given a job that i */
/*            the root of a WAITFOR= dependency chain, override and */
/*            reset that job AND every job that depends on it */
/*            (directly or transitively) back to PENDING, then */
/*            resubmit the top job immediately. As each descendant */
/*            job later completes, OJSCHED's normal FIRECHILDREN */
/*            logic fires the next one, exactly as if the whole flo */
/*            were running fresh for the first time. */
/* */
/*            External function - called as: */
/*              OJSRRTOP(jobname) */
/* */
/* RETURNS  : "rc jesid"  for the top job's resubmission */
/*            rc = 8 if the job name was not found in the control */
/*            table at all. */
/*********************************************************************/

  ARG TOPNAME
  TOPNAME = TRANSLATE(STRIP(TOPNAME))

  /*-- read the whole control table: name/waitfor/dsn/member --*/
  ADDRESS TSO "ALLOC F(RTCDD) DSN(OPENJES.CONTROL) SHR REUSE"
  ADDRESS TSO "EXECIO * DISKR RTCDD (STEM RC. FINIS"
  ADDRESS TSO "FREE F(RTCDD)"

  CN = 0
  DO RX = 1 TO RC.0
    RLINE = STRIP(RC.RX)
    IF RLINE = '' | LEFT(RLINE,1) = '*' THEN ITERATE
    EQP = POS('=',RLINE)
    IF EQP = 0 THEN ITERATE
    RKEY = TRANSLATE(STRIP(SUBSTR(RLINE,1,EQP-1)))
    RVAL = STRIP(SUBSTR(RLINE,EQP+1))
    IF RKEY = 'JOB' THEN DO
      CN = CN + 1
      CNM.CN = TRANSLATE(RVAL)
      CWAIT.CN = ''
      CDSN.CN = ''
      CMEM.CN = ''
    END
    ELSE IF CN > 0 THEN DO
      IF RKEY = 'WAITFOR' THEN CWAIT.CN = TRANSLATE(RVAL)
      IF RKEY = 'DSN'     THEN CDSN.CN  = RVAL
      IF RKEY = 'MEMBER'  THEN CMEM.CN  = TRANSLATE(RVAL)
    END
  END

  FOUNDJOB = 0
  DO CX = 1 TO CN
    IF CNM.CX = TOPNAME THEN FOUNDJOB = 1
  END
  IF FOUNDJOB = 0 THEN RETURN '8 '

  /*-- BFS over WAITFOR= edges to find every descendant of TOPNAME. */
  /*-- A job is a descendant if CURNAME is ANY ONE of its (possibly */
  /*-- comma-separated, multi-predecessor) WAITFOR= entries - reset */
  /*-- the whole chain doesn't require ALL of a job's predecessors */
  /*-- be in the reset set, just that at least one of them is. */
  VN = 1
  VISIT.1 = TOPNAME
  QHEAD = 1
  QTAIL = 1
  DO WHILE QHEAD <= QTAIL
    CURNAME = VISIT.QHEAD
    QHEAD = QHEAD + 1
    DO CX = 1 TO CN
      IF WORDPOS(CURNAME, TRANSLATE(CWAIT.CX,' ',',')) > 0 THEN DO
        ALREADY = 0
        DO VX = 1 TO VN
          IF VISIT.VX = CNM.CX THEN ALREADY = 1
        END
        IF ALREADY = 0 THEN DO
          VN = VN + 1
          VISIT.VN = CNM.CX
          QTAIL = QTAIL + 1
        END
      END
    END
  END

  /*-- reset (override) the state row for TOPNAME + every descendan */
  ADDRESS TSO "ALLOC F(RTSDD) DSN(OPENJES.STATE) SHR REUSE"
  ADDRESS TSO "EXECIO * DISKR RTSDD (STEM RS. FINIS"

  DO VX = 1 TO VN
    RNAME = VISIT.VX
    HIT = 0
    DO SX = 1 TO RS.0
      PARSE VAR RS.SX S_NAME .
      IF TRANSLATE(S_NAME) = RNAME THEN DO
        RS.SX = RNAME 'PENDING 0 0'
        HIT = 1
        LEAVE
      END
    END
    IF HIT = 0 THEN DO
      RS.0 = RS.0 + 1
      OJSIDX = RS.0
      RS.OJSIDX = RNAME 'PENDING 0 0'
    END
  END

  ADDRESS TSO "EXECIO" RS.0 "DISKW RTSDD (STEM RS. FINIS"
  ADDRESS TSO "FREE F(RTSDD)"

  NOWSTAMP = TIME('N')
  NOWHHMM  = SUBSTR(NOWSTAMP,1,2) || SUBSTR(NOWSTAMP,4,2)
  CALL OJSLOG TOPNAME, 'RRTOP', , ,
              'RESET' (VN-1) 'DESCENDANT JOB(S) TO PENDING'

  /*-- resubmit the top job now --*/
  TOPDSN = ''; TOPMEM = ''
  DO CX = 1 TO CN
    IF CNM.CX = TOPNAME THEN DO
      TOPDSN = CDSN.CX; TOPMEM = CMEM.CX
      LEAVE
    END
  END
  IF TOPDSN = '' THEN TOPDSN = 'USER.JCL'
  IF TOPMEM = '' THEN TOPMEM = TOPNAME

  SUBRESULT = OJSSUB(TOPNAME, TOPDSN, TOPMEM)
  PARSE VAR SUBRESULT SUBRC JESID
  IF JESID = '' THEN JESID = '-'

  ADDRESS TSO "ALLOC F(RTUDD) DSN(OPENJES.STATE) SHR REUSE"
  ADDRESS TSO "EXECIO * DISKR RTUDD (STEM RU. FINIS"
  DO SX = 1 TO RU.0
    PARSE VAR RU.SX U_NAME .
    IF TRANSLATE(U_NAME) = TOPNAME THEN DO
      IF SUBRC = 0 THEN
        RU.SX = TOPNAME 'RUNNING 0 0' JESID DATE('S') NOWHHMM,
                '0 DEMAND'
      ELSE
        RU.SX = TOPNAME 'PENDING 0 0'
      LEAVE
    END
  END
  ADDRESS TSO "EXECIO" RU.0 "DISKW RTUDD (STEM RU. FINIS"
  ADDRESS TSO "FREE F(RTUDD)"

  IF SUBRC = 0 THEN
    CALL OJSLOG TOPNAME, 'SUBMIT', JESID, , '(RERUN FROM TOP)'
  ELSE
    CALL OJSLOG TOPNAME, 'RRTOPFAIL', , SUBRC, ''

RETURN SUBRC JESID

