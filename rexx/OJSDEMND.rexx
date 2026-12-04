/* REXX */
/*********************************************************************/
/* MODULE   : OJSDEMND */
/* PROJECT  : OpenJES Scheduler (OJS) */
/* FUNCTION : CA-7 "DEMAND" equivalent - submit a job right now, */
/*            bypassing its TIME=/CYCLE= schedule entirely, and */
/*            update OPENJES.STATE so the monitor screen reflects */
/*            the demand immediately (JES ID, run date/time). */
/* */
/*            External function - called as:                         */
/*              OJSDEMND(jobname) */
/* */
/* RETURNS  : "rc jesid"  (same convention as OJSSUB) */
/*            rc = 8 if the job name was not found in the control */
/*            table at all. */
/*********************************************************************/

  ARG DJNAME
  DJNAME = TRANSLATE(STRIP(DJNAME))

  /*-- look up DSN/MEMBER for this job in the control table --*/
  ADDRESS TSO "ALLOC F(DEMDD) DSN(OPENJES.CONTROL) SHR REUSE"
  ADDRESS TSO "EXECIO * DISKR DEMDD (STEM DC. FINIS"
  ADDRESS TSO "FREE F(DEMDD)"

  DDSN = ''
  DMEM = ''
  INBLOCK = 0
  DO DX = 1 TO DC.0
    DLINE = STRIP(DC.DX)
    IF DLINE = '' | LEFT(DLINE,1) = '*' THEN ITERATE
    EQP = POS('=',DLINE)
    IF EQP = 0 THEN ITERATE
    DKEY = TRANSLATE(STRIP(SUBSTR(DLINE,1,EQP-1)))
    DVAL = STRIP(SUBSTR(DLINE,EQP+1))
    IF DKEY = 'JOB' THEN
      INBLOCK = (TRANSLATE(DVAL) = DJNAME)
    ELSE IF INBLOCK THEN DO
      IF DKEY = 'DSN'    THEN DDSN = DVAL
      IF DKEY = 'MEMBER' THEN DMEM = TRANSLATE(DVAL)
    END
  END

  IF INBLOCK = 0 & DDSN = '' & DMEM = '' THEN DO
    FOUNDJOB = 0
    DO DX = 1 TO DC.0
      DLINE = STRIP(DC.DX)
      EQP = POS('=',DLINE)
      IF EQP = 0 THEN ITERATE
      DKEY = TRANSLATE(STRIP(SUBSTR(DLINE,1,EQP-1)))
      DVAL = STRIP(SUBSTR(DLINE,EQP+1))
      IF DKEY = 'JOB' & TRANSLATE(DVAL) = DJNAME THEN FOUNDJOB = 1
    END
    IF FOUNDJOB = 0 THEN RETURN '8 '
  END

  IF DDSN = '' THEN DDSN = 'USER.JCL'
  IF DMEM = '' THEN DMEM = DJNAME

  SUBRESULT = OJSSUB(DJNAME, DDSN, DMEM)
  PARSE VAR SUBRESULT SUBRC JESID
  IF JESID = '' THEN JESID = '-'

  NOWSTAMP = TIME('N')
  NOWHHMM  = SUBSTR(NOWSTAMP,1,2) || SUBSTR(NOWSTAMP,4,2)

  IF SUBRC = 0 THEN DO
    CALL UPDATESTATE
    CALL OJSLOG DJNAME, 'DEMAND', JESID, , ''
  END
  ELSE
    CALL OJSLOG DJNAME, 'DEMANDFAIL', , SUBRC, ''

RETURN SUBRC JESID

/*================================================================= */
/* UPDATESTATE - REFLECT THE DEMAND IN OPENJES.STATE */
/*================================================================= */
UPDATESTATE:
  ADDRESS TSO "ALLOC F(DSTDD) DSN(OPENJES.STATE) SHR REUSE"
  ADDRESS TSO "EXECIO * DISKR DSTDD (STEM DS. FINIS"

  HIT = 0
  DO SX = 1 TO DS.0
    PARSE VAR DS.SX S_NAME S_STATUS S_RETRIES S_LASTRC S_JESID,
                    S_LRDATE S_LRTIME S_REQCNT S_LTYPE
    IF TRANSLATE(S_NAME) = DJNAME THEN DO
      IF S_REQCNT = '' THEN S_REQCNT = 0
      DS.SX = DJNAME 'RUNNING 0' SUBRC JESID DATE('S') NOWHHMM,
              S_REQCNT 'DEMAND'
      HIT = 1
      LEAVE
    END
  END
  IF HIT = 0 THEN DO
    DS.0 = DS.0 + 1
    OJSIDX = DS.0
    DS.OJSIDX = DJNAME 'RUNNING 0' SUBRC JESID DATE('S') NOWHHMM,
              '0 DEMAND'
  END

  ADDRESS TSO "EXECIO" DS.0 "DISKW DSTDD (STEM DS. FINIS"
  ADDRESS TSO "FREE F(DSTDD)"
RETURN

