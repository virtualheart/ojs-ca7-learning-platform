/* REXX */
/*********************************************************************/
/* MODULE   : OJSSUB */
/* PROJECT  : OpenJES Scheduler (OJS) */
/* FUNCTION : Submit one JCL member and capture the JES-assigned jo */
/*            ID from the SUBMIT confirmation message - CA-7 style */
/*            queue tracking needs this to correlate a scheduled jo */
/*            with its actual JES2 job number. */
/* */
/*            External function - called as:                         */
/*              OJSSUB(jobname, dsn, member) */
/*            dsn/member default to USER.JCL and jobname if omitted */
/*            preserving compatibility with earlier control tables. */
/* */
/* RETURNS  : "rc jesid"  - e.g. "0 JOB12345" */
/*            rc is the TSO SUBMIT return code; jesid is '' if the */
/*            SUBMIT confirmation message could not be parsed. */
/*********************************************************************/

  ARG SJNAME, SDSN, SMEMBER

  IF SDSN    = '' THEN SDSN    = 'USER.JCL'
  IF SMEMBER = '' THEN SMEMBER = SJNAME

  MEMBER = "'"SDSN"("SMEMBER")'"

  X = OUTTRAP('SUBLINES.')
  ADDRESS TSO "SUBMIT" MEMBER
  SUBRC = RC
  X = OUTTRAP('OFF')

  JESID = ''
  IF SUBLINES.0 > 0 THEN DO SX = 1 TO SUBLINES.0
    SL = SUBLINES.SX
    IF POS('SUBMITTED',TRANSLATE(SL)) > 0 & POS('(',SL) > 0 THEN DO
      PARSE VAR SL . '(' JESID ')' .
      LEAVE
    END
  END

RETURN SUBRC JESID

