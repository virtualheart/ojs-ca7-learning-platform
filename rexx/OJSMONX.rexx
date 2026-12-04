/* REXX */
/*********************************************************************/
/* MODULE   : OJSMONX */
/* PROJECT  : OpenJES Scheduler (OJS) */
/* FUNCTION : Job monitor / queue screen - CA-7 style. Joins */
/*            OPENJES.STATE with OPENJES.CONTROL and displays a */
/*            scrollable table via OJSMONP, now including CA-7's */
/*            own queue-maintenance vocabulary: */
/* */
/*            Each job is classified into a QUEUE code: */
/*              REQ  - PENDING, waiting on an unmet WAITFOR= */
/*              RDY  - PENDING, no unmet dependency (time/cycle-onl */
/*                     or its predecessor already completed) */
/*              ACT  - currently RUNNING */
/*              DONE - COMPLETE */
/*              FAIL - FAILED */
/*              HLD  - control-table STATUS=HELD */
/*              CNCL - control-table STATUS=CANCELLED */
/*            HLD/CNCL are checked first and override the run-state */
/*            classification, since a held/cancelled job's next run */
/*            is suspended regardless of dependency state. */
/* */
/*            PRIMARY commands (typed on COMMAND ===>): */
/*              LQ                    - show all jobs (clear filter */
/*              LQ,Q=REQ|RDY|ACT|...  - show only that queue */
/*              LQ,REQ  (etc.)        - same, shorthand without Q= */
/*              LQ,JOB=jobname        - show only that job */
/*              RQMTS,JOB=jobname     - requirements display for a */
/* */
/*            Line commands (typed in the CMD column, then Enter): */
/*              D  = DEMAND     - force this job to run now */
/*              H  = HOLD       - suspend the next scheduled run; */
/*                                prompts for an optional expiry da */
/*              R  = RELEASE    - resume a held job */
/*              CX = CANCEL     - cancel the next scheduled run */
/*              RR = RERUN      - override and queue N runs */
/*              RT = RERUN/TOP  - reset this job's whole downstream */
/*                                chain and resubmit it */
/*              FC = FORCE CMP  - mark COMPLETE without running it */
/*              RQ = REQMTS     - requirements display (same as the */
/*                                RQMTS primary command, for this r */
/*********************************************************************/

  ADDRESS ISPEXEC
  "CONTROL ERRORS RETURN"
  TBL = 'OJSMTBL'

  /*-- read control table: DSN/MEMBER/WAITFOR/TIME/CYCLE/STATUS --*/
  ADDRESS TSO "ALLOC F(MXCDD) DSN(OPENJES.CONTROL) SHR REUSE"
  ADDRESS TSO "EXECIO * DISKR MXCDD (STEM MC. FINIS"
  ADDRESS TSO "FREE F(MXCDD)"

  CN = 0
  DO MX = 1 TO MC.0
    MLINE = STRIP(MC.MX)
    IF MLINE = '' | LEFT(MLINE,1) = '*' THEN ITERATE
    EQP = POS('=',MLINE)
    IF EQP = 0 THEN ITERATE
    MKEY = TRANSLATE(STRIP(SUBSTR(MLINE,1,EQP-1)))
    MVAL = STRIP(SUBSTR(MLINE,EQP+1))
    IF MKEY = 'JOB' THEN DO
      CN = CN + 1
      CNAME.CN = TRANSLATE(MVAL)
      CDSN.CN = ''; CMEM.CN = ''; CWAIT.CN = ''; CTIME.CN = ''
      CCYCLE.CN = ''; CCTLST.CN = 'ACTIVE'
      CDAYS.CN = ''; CDOM.CN = ''; CMONTHS.CN = ''; CDATES.CN = ''
      CFREQ.CN = ''; CWAITDS.CN = ''; CWAITANY.CN = ''; CDUEOUT.CN = ''
    END
    ELSE IF CN > 0 THEN DO
      IF MKEY = 'DSN'       THEN CDSN.CN    = MVAL
      IF MKEY = 'MEMBER'    THEN CMEM.CN    = TRANSLATE(MVAL)
      IF MKEY = 'WAITFOR'   THEN CWAIT.CN   = TRANSLATE(MVAL)
      IF MKEY = 'WAITFORDS' THEN CWAITDS.CN = MVAL
      IF MKEY = 'WAITFORANY' THEN CWAITANY.CN = TRANSLATE(MVAL)
      IF MKEY = 'DUEOUT'    THEN CDUEOUT.CN = MVAL
      IF MKEY = 'TIME'      THEN CTIME.CN   = MVAL
      IF MKEY = 'CYCLE'     THEN CCYCLE.CN  = TRANSLATE(MVAL)
      IF MKEY = 'DAYS'      THEN CDAYS.CN   = TRANSLATE(MVAL)
      IF MKEY = 'DOM'       THEN CDOM.CN    = TRANSLATE(MVAL)
      IF MKEY = 'MONTHS'    THEN CMONTHS.CN = TRANSLATE(MVAL)
      IF MKEY = 'DATES'     THEN CDATES.CN  = MVAL
      IF MKEY = 'FREQ'      THEN CFREQ.CN   = TRANSLATE(MVAL)
      IF MKEY = 'STATUS'    THEN CCTLST.CN  = TRANSLATE(MVAL)
    END
  END

  /*-- normalize legacy FREQ=/DAYS=-without-CYCLE= onto CYCLE=, */
  /*-- mirroring OJSCHED's own normalization so this screen's real- */
  /*-- time-eligibility check (below) agrees with what OJSCHED will */
  /*-- actually do */
  DO CX = 1 TO CN
    IF CCYCLE.CX = '' THEN DO
      IF CFREQ.CX = 'DAILY' THEN CCYCLE.CX = 'DAILY'
      ELSE IF CFREQ.CX = 'MONTHEND' THEN DO
        CCYCLE.CX = 'MONTHLY'
        CDOM.CX   = 'LAST'
      END
      ELSE IF CDAYS.CX <> '' THEN CCYCLE.CX = 'WEEKLY'
    END
  END

  /*-- read state table --*/
  ADDRESS TSO "ALLOC F(MXSDD) DSN(OPENJES.STATE) SHR REUSE"
  ADDRESS TSO "EXECIO * DISKR MXSDD (STEM MS. FINIS"
  ADDRESS TSO "FREE F(MXSDD)"

  SN = 0
  DO MSX = 1 TO MS.0
    SL = STRIP(MS.MSX)
    IF SL = '' THEN ITERATE
    SN = SN + 1
    PARSE VAR SL SNAME.SN SRUNST.SN . SLASTRC.SN SJOBID.SN SDATE.SN,
                 STIME.SN SLEFT.SN SLTYPE.SN
    IF SLEFT.SN = '' THEN SLEFT.SN = 0
  END

  /*-- build the full in-memory job list: name, dsn/member display, */
  /*-- run state, JES id, last run date/time, RC, runs-left, and th */
  /*-- CA-7-style QUEUE classification */
  NOWSTAMP = TIME('N')
  NOWHHMM  = SUBSTR(NOWSTAMP,1,2) || SUBSTR(NOWSTAMP,4,2)
  /* SSCN (scheduled scan) window, in minutes - a   */
  LOOKAHEAD = 60
                      /* time-triggered job due within this many */
                      /* minutes shows queue SCAN instead of REQ. T */
                      /* HERE - this is a display-only preview wind */
                      /* it does not change when OJSCHED actually f */
                      /* the job (still the exact TIME= match, unch */

  ALLCNT = 0
  DO SX = 1 TO SN
    NM = SNAME.SX
    ALLCNT = ALLCNT + 1
    ALLNAME.ALLCNT  = NM
    ALLJOBID.ALLCNT = SJOBID.SX
    ALLRUNST.ALLCNT = SRUNST.SX
    ALLDATE.ALLCNT  = SDATE.SX
    ALLTIME.ALLCNT  = STIME.SX
    ALLRC.ALLCNT    = SLASTRC.SX
    ALLLEFT.ALLCNT  = SLEFT.SX

    ALLDSN.ALLCNT  = ''
    ALLLTYPE.ALLCNT = SLTYPE.SX
    CTLST = 'ACTIVE'; CWAITV = ''; CWAITDSV = ''; CWAITANYV = ''
    CDUEOUTV = ''
    CTIMEV = ''; CCYCLEV = ''; CDAYSV = ''; CDOMV = ''; CMONTHSV = ''
    CDATESV = ''
    DO CX = 1 TO CN
      IF CNAME.CX = NM THEN DO
        MEMDISP = CMEM.CX;  IF MEMDISP = '' THEN MEMDISP = NM
        ALLDSN.ALLCNT = CDSN.CX
        CTLST    = CCTLST.CX
        CWAITV   = CWAIT.CX
        CWAITDSV = CWAITDS.CX
        CWAITANYV = CWAITANY.CX
        CDUEOUTV = CDUEOUT.CX
        CTIMEV   = CTIME.CX
        CCYCLEV  = CCYCLE.CX
        CDAYSV   = CDAYS.CX
        CDOMV    = CDOM.CX
        CMONTHSV = CMONTHS.CX
        CDATESV  = CDATES.CX
        LEAVE
      END
    END

    /*-- JOBTYPE: AUTO (has some automatic trigger of its own) or R */
    /*-- (on-request only - never fires except by DEMAND/RERUN/FORC */
    IF CTIMEV <> '' | CWAITDSV <> '' | CWAITV <> '' | CWAITANYV <> '',
       THEN ALLTYPE.ALLCNT = 'AUTO'
    ELSE ALLTYPE.ALLCNT = 'RUN'

    /*-- classify into the CA-7 queue code --*/
    IF CTLST = 'HELD' THEN QC = 'HLD'
    ELSE IF CTLST = 'CANCELLED' THEN QC = 'CNCL'
    ELSE IF SRUNST.SX = 'RUNNING' THEN QC = 'ACT'
    ELSE IF SRUNST.SX = 'COMPLETE' THEN QC = 'DONE'
    ELSE IF SRUNST.SX = 'FAILED' THEN QC = 'FAIL'
    ELSE DO   /* PENDING (or blank/unknown, treated the same way) */
      /*-- track TIME/CYCLE, WAITFORDS=, WAITFOR=, and WAITFORANY= */
      /*-- conditions SEPARATELY (not just one combined flag) so a */
      /*-- blocked ONLY by "TIME hasn't arrived yet" can be told ap */
      /*-- from one blocked by a missing dataset or an incomplete */
      /*-- predecessor - that distinction is what SSCN (scheduled s */
      /*-- needs: a preview of jobs whose trigger will fire soon, n */
      /*-- just "not due right now for any reason at all." */
      TIMEOK = 1; TIMENOTYET = 0; MINSAWAY = -1
      DSOK = 1; JOBOK = 1; ANYOK = 1

      IF CTIMEV <> '' THEN DO
        IF OJSCYC(CCYCLEV, CDAYSV, CDOMV, CMONTHSV, CDATESV) = 0 THEN
          /* wrong day entirely - never SCAN */
          TIMEOK = 0
        ELSE IF NOWHHMM < CTIMEV THEN DO
          TIMEOK = 0
          TIMENOTYET = 1
          NOWMIN = SUBSTR(NOWHHMM,1,2)*60 + SUBSTR(NOWHHMM,3,2)
          TRGMIN = SUBSTR(CTIMEV,1,2)*60 + SUBSTR(CTIMEV,3,2)
          MINSAWAY = TRGMIN - NOWMIN
        END
      END

      IF CWAITDSV <> '' THEN DO
        CDSLIST = TRANSLATE(CWAITDSV,' ',',')
        DO DI = 1 TO WORDS(CDSLIST)
          DSNCHK = WORD(CDSLIST,DI)
          IF SYSDSN(DSNCHK) <> 'OK' THEN DSOK = 0
        END
      END

      IF CWAITV <> '' THEN DO
        CWLIST = TRANSLATE(CWAITV,' ',',')
        DO WI = 1 TO WORDS(CWLIST)
          WNAME = WORD(CWLIST,WI)
          PREDSTAT = ''
          DO PX = 1 TO SN
            IF SNAME.PX = WNAME THEN DO
              PREDSTAT = SRUNST.PX
              LEAVE
            END
          END
          IF PREDSTAT <> 'COMPLETE' THEN JOBOK = 0
        END
      END

      IF CWAITANYV <> '' THEN DO
        ANYLIST = TRANSLATE(CWAITANYV,' ',',')
        ANYHIT = 0
        DO WI = 1 TO WORDS(ANYLIST)
          WNAME = WORD(ANYLIST,WI)
          PREDSTAT = ''
          DO PX = 1 TO SN
            IF SNAME.PX = WNAME THEN DO
              PREDSTAT = SRUNST.PX
              LEAVE
            END
          END
          IF PREDSTAT = 'COMPLETE' THEN ANYHIT = 1
        END
        ANYOK = ANYHIT
      END

      IF TIMEOK & DSOK & JOBOK & ANYOK THEN QC = 'RDY'
      ELSE IF DSOK & JOBOK & ANYOK & TIMENOTYET & MINSAWAY >= 0,
              & MINSAWAY <= LOOKAHEAD THEN QC = 'SCAN'
      ELSE QC = 'REQ'
    END

    /*-- LATE overlay: a job that's still running or hasn't reached */
    /*-- terminal state, past its DUEOUT= deadline, shows LATE inst */
    /*-- of whatever it would otherwise show. Never overrides HLD/C */
    /*-- (explicit operator holds) or DONE/FAIL (already resolved). */
    IF CDUEOUTV <> '' THEN DO
      IF (QC = 'ACT' | QC = 'REQ' | QC = 'RDY' | QC = 'SCAN'),
         & NOWHHMM > CDUEOUTV THEN QC = 'LATE'
    END

    ALLQUEUE.ALLCNT = QC
  END

  /*-- initial filter: none (show everything) --*/
  FILTMODE = ''
  FILTVAL  = ''
  FILTMSG  = 'ALL JOBS'

  ADDRESS ISPEXEC "LIBDEF ISPPLIB DATASET ID('OJS.PANELS') STACK"

  CALL BUILDTABLE

  DO FOREVER
    ADDRESS ISPEXEC "TBTOP" TBL
    ADDRESS ISPEXEC "TBDISPL" TBL "PANEL(OJSMONP)"
    MXRC = RC
    CMD = TRANSLATE(STRIP(ZCMD))
    ZCMD = ''

    IF MXRC > 0 THEN DO               /* PF3/END or TBDISPL error    */
      IF MXRC > 4 THEN
        CALL OJSLOG '*SYSTEM','ERROR','-',MXRC,'TBDISPL OJSMONP'
      LEAVE
    END

    /*-- process any line commands entered this screen --*/
    ADDRESS ISPEXEC "TBTOP" TBL
    DO FOREVER
      ADDRESS ISPEXEC "TBSKIP" TBL
      IF RC > 0 | RC < 0 THEN LEAVE
      IF LCMD = '' THEN ITERATE
      LCMD = TRANSLATE(STRIP(LCMD))

      SELECT
        WHEN LCMD = 'D' THEN DO
          RESULT = OJSDEMND(JOBNAME)
          PARSE VAR RESULT . JOBID
          JSTAT = 'RUNNING'
          JQUE  = 'ACT'
        END

        WHEN LCMD = 'H' THEN DO
          ZPRMJOB = JOBNAME
          ZPRMTXT = 'HOLD UNTIL DATE (YYYYMMDD) - BLANK = INDEFINITE'
          ADDRESS ISPEXEC "DISPLAY PANEL(OJSPRM)"
          IF RC = 0 THEN DO
            CALL OJSHOLDR JOBNAME, 'HELD', STRIP(PRMVAL)
            JQUE = 'HLD'
          END
        END

        WHEN LCMD = 'R' THEN DO
          CALL OJSHOLDR JOBNAME, 'ACTIVE'
          JQUE = 'RDY'
        END

        WHEN LCMD = 'CX' THEN DO
          ZPRMJOB = JOBNAME
          ZPRMTXT='TYPE YES TO CONFIRM CANCEL - STOPS ALL FUTURE RUNS'
          ADDRESS ISPEXEC "DISPLAY PANEL(OJSPRM)"
          IF RC = 0 & TRANSLATE(STRIP(PRMVAL)) = 'YES' THEN DO
            CALL OJSHOLDR JOBNAME, 'CANCELLED'
            JQUE = 'CNCL'
          END
        END

        WHEN LCMD = 'RR' THEN DO
          ZPRMJOB = JOBNAME
          ZPRMTXT = 'NUMBER OF TIMES TO RUN (DEFAULT 1)'
          ADDRESS ISPEXEC "DISPLAY PANEL(OJSPRM)"
          IF RC = 0 THEN DO
            RESULT = OJSRERUN(JOBNAME, STRIP(PRMVAL))
            PARSE VAR RESULT . JOBID
            JSTAT = 'RUNNING'
            JQUE  = 'ACT'
          END
        END

        WHEN LCMD = 'RT' THEN DO
          RESULT = OJSRRTOP(JOBNAME)
          PARSE VAR RESULT . JOBID
          JSTAT = 'RUNNING'
          JQUE  = 'ACT'
        END

        WHEN LCMD = 'FC' THEN DO
          ZPRMJOB = JOBNAME
          ZPRMTXT = 'TYPE YES TO CONFIRM FORCE COMPLETE - NO JCL RUNS'
          ADDRESS ISPEXEC "DISPLAY PANEL(OJSPRM)"
          IF RC = 0 & TRANSLATE(STRIP(PRMVAL)) = 'YES' THEN DO
            CALL OJSFORCE JOBNAME
            JSTAT = 'COMPLETE'
            JRC     = '0000'
            JQUE  = 'DONE'
          END
        END

        WHEN LCMD = 'RQ' THEN
          CALL SHOWRQMTS JOBNAME

        OTHERWISE NOP
      END

      LCMD = ''
      ADDRESS ISPEXEC "TBPUT" TBL
      CALL SYNCALL JOBNAME    /* keep the master list in step, so a  */
                               /* later re-filter shows current dat */
    END

    /*-- now handle any primary command entered this screen --*/
    IF CMD = 'LQ' | LEFT(CMD,3) = 'LQ,' | LEFT(CMD,3) = 'LQ ' THEN
      CALL HANDLELQ CMD
    ELSE IF CMD = 'RQMTS' | LEFT(CMD,6) = 'RQMTS,' |,
      LEFT(CMD,6) = 'RQMTS ' THEN
      CALL HANDLERQMTS CMD
  END

  ADDRESS ISPEXEC "LIBDEF ISPPLIB"
  ADDRESS ISPEXEC "TBEND" TBL

EXIT 0

/*================================================================= */
/* BUILDTABLE - (RE)CREATE OJSMTBL FROM THE ALL* ARRAYS, APPLYING T */
/*              CURRENT FILTMODE/FILTVAL */
/*================================================================= */
BUILDTABLE:
  "TBQUERY" TBL
  IF RC = 0 THEN ADDRESS ISPEXEC "TBEND" TBL

  /* ISPF creates table variables at their current REXX length.   */
  /* Pre-size them so long names / data sets are not cut at 8.     */
  JOBNAME = COPIES(' ',11)
  LCMD    = COPIES(' ',5)
  JQUE    = COPIES(' ',5)
  JTY     = COPIES(' ',5)
  JOBID   = COPIES(' ',9)
  JSTAT   = COPIES(' ',8)
  JDSN    = COPIES(' ',14)
  JDT     = COPIES(' ',9)
  JTM     = COPIES(' ',7)
  JRC     = COPIES(' ',5)
  JLEFT   = COPIES(' ',6)
  ADDRESS ISPEXEC "TBCREATE" TBL "KEYS(JOBNAME) NAMES(LCMD JQUE,
      JTY JOBID JSTAT JDSN JDT JTM JRC JLEFT) NOWRITE"

  DO AX = 1 TO ALLCNT
    MATCH = 1
    IF FILTMODE = 'JOB' THEN
      MATCH = (ALLNAME.AX = FILTVAL)
    ELSE IF FILTMODE = 'Q' THEN
      MATCH = (ALLQUEUE.AX = FILTVAL)

    IF MATCH THEN DO
      JOBNAME = ALLNAME.AX
      JQUE  = ALLQUEUE.AX
      JTY   = ALLTYPE.AX
      JOBID   = ALLJOBID.AX
      JSTAT = ALLRUNST.AX
      JDSN    = ALLDSN.AX
      JDT   = ALLDATE.AX
      JTM   = ALLTIME.AX
      JRC     = ALLRC.AX
      JLEFT   = ALLLEFT.AX
      LCMD    = ''
      ADDRESS ISPEXEC "TBADD" TBL
    END
  END
RETURN

/*================================================================= */
/* SYNCALL - PUSH A JUST-CHANGED ROW'S FIELDS BACK INTO THE ALL* MA */
/*================================================================= */
SYNCALL:
  PARSE ARG SNM
  DO AX = 1 TO ALLCNT
    IF ALLNAME.AX = SNM THEN DO
      ALLQUEUE.AX  = JQUE
      ALLJOBID.AX  = JOBID
      ALLRUNST.AX  = JSTAT
      ALLRC.AX     = JRC
      ALLLEFT.AX   = JLEFT
      LEAVE
    END
  END
RETURN

/*================================================================= */
/* HANDLELQ - PARSE AND APPLY AN "LQ" PRIMARY COMMAND */
/*================================================================= */
HANDLELQ:
  PARSE ARG LQCMD
  LQCMD2 = TRANSLATE(LQCMD, ' ', ',')
  PARSE VAR LQCMD2 . QUAL .
  QUAL = TRANSLATE(STRIP(QUAL))

  IF QUAL = '' THEN DO
    FILTMODE = ''; FILTVAL = ''; FILTMSG = 'ALL JOBS'
  END
  ELSE IF LEFT(QUAL,4) = 'JOB=' THEN DO
    FILTVAL = SUBSTR(QUAL,5)
    FILTMODE = 'JOB'; FILTMSG = 'JOB='FILTVAL
  END
  ELSE DO
    IF LEFT(QUAL,2) = 'Q=' THEN FILTVAL = SUBSTR(QUAL,3)
    ELSE FILTVAL = QUAL
    FILTMODE = 'Q'; FILTMSG = 'QUEUE='FILTVAL
  END

  CALL BUILDTABLE
RETURN

/*================================================================= */
/* HANDLERQMTS - PARSE "RQMTS,JOB=name" AND SHOW THE REQUIREMENTS */
/*               DISPLAY FOR THAT JOB */
/*================================================================= */
HANDLERQMTS:
  PARSE ARG RQCMD
  RQCMD2 = TRANSLATE(RQCMD, ' ', ',')
  PARSE VAR RQCMD2 . QUAL .
  QUAL = TRANSLATE(STRIP(QUAL))
  IF LEFT(QUAL,4) = 'JOB=' THEN RQJOBNM = SUBSTR(QUAL,5)
  ELSE RQJOBNM = QUAL
  IF RQJOBNM = '' THEN RETURN
  CALL SHOWRQMTS RQJOBNM
RETURN

/*================================================================= */
/* SHOWRQMTS - BUILD AND DISPLAY THE REQUIREMENTS EXPLANATION FOR O */
/*             JOB (WHY IT IS IN ITS CURRENT QUEUE) */
/*================================================================= */
SHOWRQMTS:
  PARSE ARG RQNAME
  RQNAME = TRANSLATE(STRIP(RQNAME))

  FOUND = 0
  DO AX = 1 TO ALLCNT
    IF ALLNAME.AX = RQNAME THEN DO
      FOUND = 1
      RQJOB = ALLNAME.AX
      RQQ   = ALLQUEUE.AX
      LEAVE
    END
  END
  IF FOUND = 0 THEN DO
    RQJOB = RQNAME
    RQQ   = '?'
    RQTXT1 = 'JOB NOT FOUND IN OPENJES.STATE - RUN THE SCHEDULER'
    RQTXT2 = 'AT LEAST ONCE SO EVERY CONTROL-TABLE JOB GETS A ROW.'
    RQTXT3 = ''
    ADDRESS ISPEXEC "DISPLAY PANEL(OJSRQD)"
    RETURN
  END

  MYWAIT = ''; MYTIME = ''; MYCYCLE = ''; MYWAITDS = ''
  MYDAYS = ''; MYDOM = ''; MYMONTHS = ''; MYDATES = ''
  MYWAITANY = ''; MYDUEOUT = ''
  DO CX = 1 TO CN
    IF CNAME.CX = RQNAME THEN DO
      MYWAIT = CWAIT.CX; MYTIME = CTIME.CX; MYCYCLE = CCYCLE.CX
      MYWAITDS = CWAITDS.CX
      MYWAITANY = CWAITANY.CX; MYDUEOUT = CDUEOUT.CX
      MYDAYS = CDAYS.CX; MYDOM = CDOM.CX; MYMONTHS = CMONTHS.CX
      MYDATES = CDATES.CX
      LEAVE
    END
  END

  IF RQQ = 'HLD' THEN DO
    RQTXT1 = 'JOB IS HELD - NEXT SCHEDULED RUN IS SUSPENDED.'
    RQTXT2 = 'RELEASE IT (LINE COMMAND R) TO MAKE IT ELIGIBLE AGAIN.'
    RQTXT3 = ''
  END
  ELSE IF RQQ = 'CNCL' THEN DO
    RQTXT1 = 'JOB IS CANCELLED - NEXT SCHEDULED RUN WILL NOT OCCUR.'
    RQTXT2 = 'SET IT ACTIVE AGAIN VIA THE JOB DEFINITION SCREEN.'
    RQTXT3 = ''
  END
  ELSE IF RQQ = 'LATE' THEN DO
    RQTXT1='PAST ITS DUE-OUT TIME (DUEOUT='MYDUEOUT', NOW='NOWHHMM').'
    RQTXT2 = 'THIS JOB SHOULD HAVE STARTED OR FINISHED BY NOW.'
    RQTXT3 = 'REAL CA-7 CALLS THIS "LATE" - SEE doc/CA7-FIDELITY.md.'
  END
  ELSE IF MYWAIT = '' & MYWAITDS = '' & MYTIME = '' & MYWAITANY = '',
     THEN DO
    RQTXT1 = 'NO TRIGGER CONDITIONS AT ALL - NEVER FIRES ON ITS OWN.'
    RQTXT2 = 'ONLY DEMAND, RERUN, OR FORCE COMPLETE CAN MOVE THIS JOB.'
    RQTXT3 = ''
  END
  ELSE DO
    /*-- a job may combine time/cycle, dataset, and job-dependency */
    /*-- requirements - report on whichever are actually present */
    LINE1 = ''; LINE2 = ''; ALLGOOD = 1

    IF MYTIME <> '' THEN DO
      MYELIGT = (NOWHHMM >= MYTIME)
      MYELIGC = OJSCYC(MYCYCLE, MYDAYS, MYDOM, MYMONTHS, MYDATES)
      LINE1 = LINE1 'TIME='MYTIME'/'MYCYCLE
      IF MYELIGT = 0 THEN DO
        NOWMIN = SUBSTR(NOWHHMM,1,2)*60 + SUBSTR(NOWHHMM,3,2)
        TRGMIN = SUBSTR(MYTIME,1,2)*60 + SUBSTR(MYTIME,3,2)
        LINE2 = LINE2 'TIME NOT YET ARRIVED (NOW='NOWHHMM',',
                (TRGMIN-NOWMIN) 'MIN AWAY).'
        ALLGOOD = 0
      END
      ELSE IF MYELIGC = 0 THEN DO
        LINE2 = LINE2 'CYCLE DOES NOT MATCH TODAY.'
        ALLGOOD = 0
      END
    END

    IF MYWAITDS <> '' THEN DO
      MYDSLIST = TRANSLATE(MYWAITDS,' ',',')
      DSOUT = ''
      DO DI = 1 TO WORDS(MYDSLIST)
        DSNCHK = WORD(MYDSLIST,DI)
        IF SYSDSN(DSNCHK) <> 'OK' THEN DSOUT = DSOUT DSNCHK
      END
      LINE1 = LINE1 'DSN:'MYWAITDS
      IF DSOUT <> '' THEN DO
        LINE2 = LINE2 'MISSING DATASET(S):' STRIP(DSOUT)
        ALLGOOD = 0
      END
    END

    IF MYWAIT <> '' THEN DO
      MYWLIST = TRANSLATE(MYWAIT,' ',',')
      OUTSTAND = ''
      DO WI = 1 TO WORDS(MYWLIST)
        WNAME = WORD(MYWLIST,WI)
        PREDRUNST = '?'
        DO AX = 1 TO ALLCNT
          IF ALLNAME.AX = WNAME THEN DO
            PREDRUNST = ALLRUNST.AX
            LEAVE
          END
        END
        IF PREDRUNST <> 'COMPLETE' THEN OUTSTAND = OUTSTAND WNAME
      END
      LINE1 = LINE1 'JOB(ALL):'MYWAIT
      IF OUTSTAND <> '' THEN DO
        LINE2 = LINE2 'STILL RUNNING/PENDING:' STRIP(OUTSTAND)
        ALLGOOD = 0
      END
    END

    IF MYWAITANY <> '' THEN DO
      ANYWLIST = TRANSLATE(MYWAITANY,' ',',')
      ANYSTAT = ''; ANYSATIS = 0
      DO WI = 1 TO WORDS(ANYWLIST)
        WNAME = WORD(ANYWLIST,WI)
        PREDRUNST = '?'
        DO AX = 1 TO ALLCNT
          IF ALLNAME.AX = WNAME THEN DO
            PREDRUNST = ALLRUNST.AX
            LEAVE
          END
        END
        ANYSTAT = ANYSTAT WNAME'('PREDRUNST')'
        IF PREDRUNST = 'COMPLETE' THEN ANYSATIS = 1
      END
      LINE1 = LINE1 'JOB(ANY):'MYWAITANY
      IF ANYSATIS = 0 THEN DO
        LINE2 = LINE2 'NONE YET COMPLETE (NEED ANY ONE OF):'
        LINE2 = LINE2 STRIP(ANYSTAT)
        ALLGOOD = 0
      END
    END

    RQTXT1 = 'REQUIRES -' STRIP(LINE1)
    IF ALLGOOD THEN DO
      RQTXT2 = ''
      RQTXT3 = 'ALL CONDITIONS MET - READY TO SUBMIT.'
    END
    ELSE DO
      RQTXT2 = STRIP(LINE2)
      IF RQQ = 'SCAN' THEN
        RQTXT3 = 'SSCN: COMING UP SOON - WITHIN THE' LOOKAHEAD,
                 'MINUTE SCAN WINDOW.'
      ELSE
        RQTXT3 = 'REMAINS IN REQ UNTIL ALL OF THE ABOVE ARE SATISFIED.'
    END
  END

  ADDRESS ISPEXEC "DISPLAY PANEL(OJSRQD)"
RETURN

