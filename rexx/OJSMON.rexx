/* REXX */
/*********************************************************************/
/* MODULE   : OJSMON */
/* PROJECT  : OpenJES Scheduler (OJS) */
/* FUNCTION : Determine the JES2 state of a previously submitted jo */
/*            and, once it has produced output, extract its          */
/*            condition code or ABEND code. */
/* */
/*            External function - called as OJSMON(jobname).         */
/* */
/* METHOD   : 1. TSO STATUS jobname  -> coarse queue position */
/*            2. If output is available, TSO OUTPUT jobname */
/*               PRINT(ddname) routes the job log to a work dataset */
/*               which is scanned for IEF142I / IEF450I style */
/*               condition-code and abend messages. */
/*            This mirrors how operators checked job results before */
/*            SDSF became universal, and needs no ISPF/SDSF service */
/* */
/* RETURNS  : 'WAITING'    - queued, not yet running */
/*            'RUNNING'    - executing */
/*            'DONE nnnn'  - completed, condition code nnnn */
/*            'ABEND'      - completed abnormally */
/*            'UNKNOWN'    - could not be determined this cycle */
/*********************************************************************/

  ARG MJNAME

  X = OUTTRAP('STLINES.')
  ADDRESS TSO "STATUS" MJNAME
  STATRC = RC
  X = OUTTRAP('OFF')

  STATTEXT = ''
  DO SX = 1 TO STLINES.0
    STATTEXT = STATTEXT STLINES.SX
  END
  STATTEXT = TRANSLATE(STATTEXT)

  IF POS('NOT FOUND',STATTEXT) > 0 THEN RETURN 'PURGED'
  IF POS('INPUT QUEUE',STATTEXT)  > 0 THEN RETURN 'WAITING'
  IF POS('READER QUEUE',STATTEXT) > 0 THEN RETURN 'WAITING'
  IF POS('EXECUTING',STATTEXT)    > 0 THEN RETURN 'RUNNING'
  IF POS('ACTIVE',STATTEXT)       > 0 THEN RETURN 'RUNNING'

  IF POS('OUTPUT QUEUE',STATTEXT) = 0 THEN RETURN 'UNKNOWN'

  /*-- job has finished executing - pull the job log and inspect it */

  /* MONOUT must already be allocated by the caller (OJSCHED.jcl  */
  /* has a //MONOUT DD).  If it is not, the job has finished but   */
  /* the log cannot be read - report DONE with an unknown RC.      */
  X = LISTDSI('MONOUT FILE')
  IF X <> 0 THEN RETURN 'DONE ----'

  X = OUTTRAP('OFF')
  ADDRESS TSO "OUTPUT" MJNAME "PRINT(MONOUT) DELETE"
  OUTRC = RC

  "EXECIO * DISKR MONOUT (STEM OJ. FINIS"

  IF OUTRC > 0 | OJ.0 = 0 THEN RETURN 'DONE ----'

  RESULT = 'UNKNOWN'
  DO OX = 1 TO OJ.0
    OLINE = TRANSLATE(OJ.OX)
    IF POS('ABEND',OLINE) > 0 THEN DO
      RESULT = 'ABEND'
      LEAVE
    END
    IF POS('COND CODE',OLINE) > 0 THEN DO
      CCPOS = POS('COND CODE',OLINE) + 10
      CCVAL = STRIP(SUBSTR(OLINE,CCPOS,4))
      IF DATATYPE(CCVAL,'N') THEN DO
        RESULT = 'DONE' RIGHT(CCVAL,4,'0')
      END
    END
  END

RETURN RESULT

