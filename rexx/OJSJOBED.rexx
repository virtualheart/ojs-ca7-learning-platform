/* REXX */
/*********************************************************************/
/* MODULE   : OJSJOBED */
/* PROJECT  : OpenJES Scheduler (OJS) */
/* FUNCTION : Job definition maintenance - CA-7 "job definition */
/*            screen" equivalent. Loads OPENJES.CONTROL into an ISP */
/*            table, shows a one-line job list via OJSJOBP, and  */
/*            edits one job on OJSJOBE. PF7/PF8 are handled by    */
/*            TBDISPL; supports ADD (OJSADDP prompt) and DEL, and  */
/*            rewrites OPENJES.CONTROL on exit (PF3).                */
/*            exit (PF3). */
/*********************************************************************/

  ADDRESS ISPEXEC
  "CONTROL ERRORS RETURN"
  TBL = 'OJSJTBL'

  /* ISPF creates table variables at their current REXX length, so */
  /* pre-size every field before TBCREATE; otherwise long data set  */
  /* names and 9/10-character job names are truncated to 8 bytes.   */
  JOBNAME  = COPIES(' ',11)
  DSN      = COPIES(' ',44)
  MEMBER   = COPIES(' ',9)
  JTIME    = COPIES(' ',7)
  COND     = COPIES(' ',6)
  MAXRTRY  = COPIES(' ',9)
  CYCLE    = COPIES(' ',10)
  DAYS     = COPIES(' ',28)
  DOM      = COPIES(' ',8)
  MONTHS   = COPIES(' ',12)
  DATES    = COPIES(' ',20)
  WAITFOR  = COPIES(' ',26)
  WFDS     = COPIES(' ',24)
  WFANY    = COPIES(' ',18)
  DUEOUT   = COPIES(' ',8)
  NEXTJOB  = COPIES(' ',9)
  JSTATUS  = COPIES(' ',12)
  HOLDDATE = COPIES(' ',10)
  "TBCREATE" TBL "KEYS(JOBNAME) NAMES(DSN MEMBER JTIME COND MAXRTRY,
      CYCLE DAYS DOM MONTHS DATES WAITFOR WFDS WFANY DUEOUT,
      NEXTJOB JSTATUS HOLDDATE), NOWRITE"

  /*-- load OPENJES.CONTROL into the table --*/
  ADDRESS TSO "ALLOC F(JEDD) DSN(OPENJES.CONTROL) SHR REUSE"
  ADDRESS TSO "EXECIO * DISKR JEDD (STEM JC. FINIS"
  ADDRESS TSO "FREE F(JEDD)"

  JOBNAME=''; DSN=''; MEMBER=''; JTIME=''; COND='0000'; MAXRTRY='0'
  CYCLE=''; DAYS=''; DOM=''; MONTHS=''; DATES=''; WAITFOR=''
  WFDS=''; WFANY=''; DUEOUT=''
  NEXTJOB=''; JSTATUS='ACTIVE'; HOLDDATE=''
  HAVEJOB = 0
  DOCN. = 0          /* STEM-WIDE DEFAULTS */
  CMTN. = 0
  PENDN = 0
  HDRN  = 0
  TAILN = 0
  AFTERJOB = 0
  FIRSTJOB = 1

  /*-- DOCN./DOCL. carry each job's DOC= notes through the session. */
  /*-- CMTN./CMTL. do the same for comment and divider lines: a full */
  /*-- rewrite can only re-emit fields held in the ISPF table, so   */
  /*-- comments are captured as pending lines and reattached to the */
  /*-- job that follows them. The leading block becomes HDRL./HDRN.  */
  DO JX = 1 TO JC.0
    JRAW = JC.JX
    JLINE = STRIP(JRAW)
    IF JLINE = '' | LEFT(JLINE,1) = '*' THEN DO
      IF JLINE = '*' & AFTERJOB THEN DO
        AFTERJOB = 0
        ITERATE
      END
      PENDN = PENDN + 1
      PENDL.PENDN = JRAW
      ITERATE
    END
    EQP = POS('=',JLINE)
    IF EQP = 0 THEN ITERATE
    JKEY = TRANSLATE(STRIP(SUBSTR(JLINE,1,EQP-1)))
    JVAL = STRIP(SUBSTR(JLINE,EQP+1))
    IF JKEY = 'JOB' THEN DO
      IF HAVEJOB THEN ADDRESS ISPEXEC "TBADD" TBL
      IF FIRSTJOB THEN DO
        HDRN = PENDN
        DO HI = 1 TO PENDN
          HDRL.HI = PENDL.HI
        END
        FIRSTJOB = 0
      END
      ELSE IF PENDN > 0 THEN DO
        JNAME = JVAL
        CMTN.JNAME = PENDN
        DO CI = 1 TO PENDN
          CMTL.JNAME.CI = PENDL.CI
        END
      END
      PENDN = 0
      JOBNAME=TRANSLATE(JVAL); DSN=''; MEMBER=''; JTIME=''
      COND='0000'; MAXRTRY='0'; CYCLE=''; DAYS=''; DOM=''
      MONTHS=''; DATES=''; WAITFOR=''; WFDS=''; NEXTJOB=''
      WFANY=''; DUEOUT=''
      JSTATUS='ACTIVE'; HOLDDATE=''
      HAVEJOB = 1
      DOCN.JOBNAME = 0
      AFTERJOB = 1
    END
    ELSE DO
      SELECT
        WHEN JKEY = 'DSN'      THEN DSN     = JVAL
        WHEN JKEY = 'MEMBER'   THEN MEMBER  = TRANSLATE(JVAL)
        WHEN JKEY = 'TIME'     THEN JTIME   = JVAL
        WHEN JKEY = 'COND'     THEN COND    = JVAL
        WHEN JKEY = 'MAXRETRY' THEN MAXRTRY = JVAL
        WHEN JKEY = 'CYCLE'    THEN CYCLE   = TRANSLATE(JVAL)
        WHEN JKEY = 'DAYS'     THEN DAYS    = TRANSLATE(JVAL)
        WHEN JKEY = 'DOM'      THEN DOM     = TRANSLATE(JVAL)
        WHEN JKEY = 'MONTHS'   THEN MONTHS  = TRANSLATE(JVAL)
        WHEN JKEY = 'DATES'    THEN DATES   = JVAL
        WHEN JKEY = 'WAITFOR'  THEN WAITFOR   = TRANSLATE(JVAL)
        WHEN JKEY = 'WAITFORDS' THEN WFDS = JVAL
        WHEN JKEY = 'WAITFORANY' THEN WFANY = TRANSLATE(JVAL)
        WHEN JKEY = 'DUEOUT'   THEN DUEOUT  = JVAL
        WHEN JKEY = 'NEXT'     THEN NEXTJOB = TRANSLATE(JVAL)
        WHEN JKEY = 'STATUS'   THEN JSTATUS  = TRANSLATE(JVAL)
        WHEN JKEY = 'HOLDDATE' THEN HOLDDATE = JVAL
        WHEN JKEY = 'DOC'      THEN DO
          DN = DOCN.JOBNAME + 1
          DOCN.JOBNAME = DN
          DOCL.JOBNAME.DN = JVAL
        END
        OTHERWISE NOP
      END
      AFTERJOB = 1
    END
  END
  TAILN = PENDN
  DO TI = 1 TO PENDN
    TAILL.TI = PENDL.TI
  END
  IF HAVEJOB THEN ADDRESS ISPEXEC "TBADD" TBL
  ADDRESS ISPEXEC "LIBDEF ISPPLIB DATASET ID('OJS.PANELS') STACK"
  ADDRESS ISPEXEC "TBTOP" TBL

  DO FOREVER
    ADDRESS ISPEXEC "TBDISPL" TBL "PANEL(OJSJOBP)"
    JEDRC = RC
    ADDRESS ISPEXEC "TBPUT" TBL
    ZCMD = STRIP(ZCMD)
    SCMD = TRANSLATE(STRIP(LCMD))
    LCMD = ''

    /* PF3 (RC=4) saves and exits; do not log it as an error.   */
    /* Check it before line commands so a stale command is gone. */
    IF JEDRC = 4 THEN LEAVE
    /* Genuine TBDISPL errors (RC >= 8) are logged. */
    IF JEDRC > 4 | JEDRC < 0 THEN DO
      CALL OJSLOG '*SYSTEM','ERROR','-',JEDRC,
                  'TBDISPL OJSJOBP 'ZERRSM ZERRLM
      LEAVE
    END

    IF ZCMD = 'ADD' THEN DO
      ADDNEW = ''
      ADDRESS ISPEXEC "DISPLAY PANEL(OJSADDP)"
      IF RC = 0 THEN DO
        NEWN = TRANSLATE(STRIP(ADDNEW))
        IF NEWN <> '' THEN DO
          /* build the row BEFORE TBBOTTOM so the current row's */
          /* variables cannot overwrite the new key             */
          JOBNAME=NEWN
          DSN=''; MEMBER=''; JTIME=''; COND='0000'
          MAXRTRY='0'; CYCLE=''; DAYS=''; DOM=''; MONTHS=''; DATES=''
          WAITFOR=''; WFDS=''; WFANY=''; DUEOUT=''
          NEXTJOB=''; JSTATUS='ACTIVE'
          HOLDDATE=''
          ADDRESS ISPEXEC "TBADD" TBL
          IF RC = 0 THEN DO
            /* TBADD may place the row before the current row; walk  */
            /* the table so OJSJOBE edits the job just created.      */
            ADDRESS ISPEXEC "TBTOP" TBL
            DO FOREVER
              ADDRESS ISPEXEC "TBSKIP" TBL
              IF RC <> 0 THEN LEAVE
              IF JOBNAME = NEWN THEN LEAVE
            END
            CALL EDITROW
          END
          ELSE
            CALL OJSLOG '*SYSTEM','ERROR','-',RC,'TBADD 'JOBNAME
        END
      END
      ITERATE
    END

    IF ZCMD = 'DEL' | SCMD = 'D' THEN DO
      ADDRESS ISPEXEC "TBDELETE" TBL
      IF RC > 0 THEN
        CALL OJSLOG '*SYSTEM','ERROR','-',RC,'TBDELETE FAILED'
      ITERATE
    END

    IF SCMD = 'E' | SCMD = 'S' THEN DO
      CALL EDITROW
      ITERATE
    END
  END

  ADDRESS ISPEXEC "LIBDEF ISPPLIB"

  CALL REWRITECONTROL

  ADDRESS ISPEXEC "TBEND" TBL

EXIT 0

/*================================================================= */
/* EDITROW - DISPLAY OJSJOBE FOR THE CURRENT TABLE ROW AND SAVE IT */
/*================================================================= */
EDITROW:
  ADDRESS ISPEXEC "DISPLAY PANEL(OJSJOBE)"
  IF RC = 0 THEN
    ADDRESS ISPEXEC "TBPUT" TBL
  ELSE
    ADDRESS ISPEXEC "TBGET" TBL
RETURN

/*================================================================= */
/* REWRITECONTROL - REBUILD OPENJES.CONTROL FROM THE EDITED TABLE */
/*================================================================= */
REWRITECONTROL:
  ADDRESS ISPEXEC "TBTOP" TBL
  OC.0 = 0
  DO HI = 1 TO HDRN
    OC.0 = OC.0 + 1
    OJSIDX = OC.0
    OC.OJSIDX = HDRL.HI
  END
  DO FOREVER
    ADDRESS ISPEXEC "TBSKIP" TBL
    IF RC > 0 THEN LEAVE
    IF JOBNAME = '' THEN ITERATE
    CN = CMTN.JOBNAME
    DO CI = 1 TO CN
      OC.0 = OC.0 + 1
      OJSIDX = OC.0
      OC.OJSIDX = CMTL.JOBNAME.CI
    END

    /*-- JCL existence check - a job pointing at a DSN(MEMBER) that */
    /*-- doesn't exist is a dangling reference that would only surf */
    /*-- as a submit failure much later, at OJSCHED's own run time. */
    /*-- Catch it here instead, and offer a starter stub so definin */
    /*-- brand-new custom job doesn't require switching to ISPF Edi */
    /*-- first just to have something for it to point at. */
    EFFDSN = DSN;    IF EFFDSN = '' THEN EFFDSN = 'USER.JCL'
    EFFMEM = MEMBER; IF EFFMEM = '' THEN EFFMEM = JOBNAME
    IF SYSDSN(EFFDSN'('EFFMEM')') <> 'OK' THEN DO
      ZPRMJOB = JOBNAME
      ZPRMTXT = 'JCL NOT FOUND - YES=CREATE STUB, BLANK=SAVE'
      ADDRESS ISPEXEC "DISPLAY PANEL(OJSPRM)"
      IF RC = 0 & TRANSLATE(STRIP(PRMVAL)) = 'YES' THEN
        CALL MAKESTUB JOBNAME, EFFDSN, EFFMEM
    END

    OC.0 = OC.0 + 1; OJSIDX = OC.0;  OC.OJSIDX = 'JOB='JOBNAME
    IF DSN     <> '' THEN DO
    OC.0=OC.0+1
    OJSIDX = OC.0
    OC.OJSIDX='DSN='DSN
    END
    IF MEMBER  <> '' THEN DO
    OC.0=OC.0+1
    OJSIDX = OC.0
    OC.OJSIDX='MEMBER='MEMBER
    END
    IF JTIME   <> '' THEN DO
    OC.0=OC.0+1
    OJSIDX = OC.0
    OC.OJSIDX='TIME='JTIME
    END
    IF CYCLE   <> '' THEN DO
    OC.0=OC.0+1
    OJSIDX = OC.0
    OC.OJSIDX='CYCLE='CYCLE
    END
    IF DAYS    <> '' THEN DO
    OC.0=OC.0+1
    OJSIDX = OC.0
    OC.OJSIDX='DAYS='DAYS
    END
    IF DOM     <> '' THEN DO
    OC.0=OC.0+1
    OJSIDX = OC.0
    OC.OJSIDX='DOM='DOM
    END
    IF MONTHS  <> '' THEN DO
    OC.0=OC.0+1
    OJSIDX = OC.0
    OC.OJSIDX='MONTHS='MONTHS
    END
    IF DATES   <> '' THEN DO
    OC.0=OC.0+1
    OJSIDX = OC.0
    OC.OJSIDX='DATES='DATES
    END
    IF NEXTJOB <> '' THEN DO
    OC.0=OC.0+1
    OJSIDX = OC.0
    OC.OJSIDX='NEXT='NEXTJOB
    END
    IF COND    <> '' THEN DO
    OC.0=OC.0+1
    OJSIDX = OC.0
    OC.OJSIDX='COND='COND
    END
    IF MAXRTRY <> '' THEN DO
    OC.0=OC.0+1
    OJSIDX = OC.0
    OC.OJSIDX='MAXRETRY='MAXRTRY
    END
    IF WAITFOR <> '' THEN DO
    OC.0=OC.0+1
    OJSIDX = OC.0
    OC.OJSIDX='WAITFOR='WAITFOR
    END
    IF WFDS <> '' THEN DO
      OC.0=OC.0+1; OJSIDX = OC.0;  OC.OJSIDX='WAITFORDS='WFDS
    END
    IF WFANY <> '' THEN DO
      OC.0=OC.0+1; OJSIDX = OC.0;  OC.OJSIDX='WAITFORANY='WFANY
    END
    IF DUEOUT  <> '' THEN DO
    OC.0=OC.0+1
    OJSIDX = OC.0
    OC.OJSIDX='DUEOUT='DUEOUT
    END
    IF JSTATUS <> '' THEN DO
    OC.0=OC.0+1
    OJSIDX = OC.0
    OC.OJSIDX='STATUS='JSTATUS
    END
    IF JSTATUS = 'HELD' & HOLDDATE <> '' THEN DO
      OC.0=OC.0+1; OJSIDX = OC.0;  OC.OJSIDX='HOLDDATE='HOLDDATE
    END
    DN = DOCN.JOBNAME
    IF DN > 0 THEN DO DI = 1 TO DN
      OC.0 = OC.0 + 1
      OJSIDX = OC.0
      OC.OJSIDX = 'DOC='DOCL.JOBNAME.DI
    END
    OC.0 = OC.0 + 1; OJSIDX = OC.0;  OC.OJSIDX = '*'
  END
  DO TI = 1 TO TAILN
    OC.0 = OC.0 + 1
    OJSIDX = OC.0
    OC.OJSIDX = TAILL.TI
  END

  ADDRESS TSO "ALLOC F(JEWDD) DSN(OPENJES.CONTROL) SHR REUSE"
  ADDRESS TSO "EXECIO" OC.0 "DISKW JEWDD (STEM OC. FINIS"
  ADDRESS TSO "FREE F(JEWDD)"
RETURN

/*================================================================= */
/* MAKESTUB - WRITE A MINIMAL STARTER JCL MEMBER SO A BRAND-NEW CUS */
/*            JOB HAS SOMETHING TO POINT AT. STANDARD TSO/PDS BEHAV */
/*            CREATES THE NEW MEMBER AS PART OF THE WRITE - THE TAR */
/*            DATASET (E.G. USER.JCL) MUST ALREADY EXIST AS A PDS; */
/*            THE MEMBER ITSELF IS NEW. */
/*================================================================= */
MAKESTUB:
  PARSE ARG SJOB, SDSN, SMEM
  STUB.1 = '//'LEFT(SJOB,8) "JOB (OJS),'CUSTOM JOB',CLASS=A,MSGCLASS=A"
  STUB.2 = '//*------------------------------------------------*'
  STUB.3 = '//* STARTER STUB - GENERATED BY OJSJOBED.          *'
  STUB.4 = '//* REPLACE STEP1 WITH THE ACTUAL WORK.            *'
  STUB.5 = '//*------------------------------------------------*'
  STUB.6 = '//STEP1    EXEC PGM=IEFBR14'
  ADDRESS TSO "ALLOC F(JESTUBD) DSN("SDSN"("SMEM")) SHR REUSE"
  ADDRESS TSO "EXECIO 6 DISKW JESTUBD (STEM STUB. FINIS"
  WRC = RC
  ADDRESS TSO "FREE F(JESTUBD)"
  IF WRC = 0 THEN
    CALL OJSLOG SJOB, 'STUBGEN', , ,
                'STARTER JCL STUB CREATED IN' SDSN'('SMEM')'
RETURN

