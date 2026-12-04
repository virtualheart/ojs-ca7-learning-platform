/* REXX */
/*********************************************************************/
/* MODULE   : OJSFLOWX */
/* PROJECT  : OpenJES Scheduler (OJS) */
/* FUNCTION : Job Flow structure view - visualizes the hierarchical */
/*            predecessor/successor job flow as an indented tree, */
/*            reading only from OPENJES.CONTROL/OPENJES.STATE (same */
/*            data every other screen already uses). This subsumes */
/*            two roadmap items at once: a "reverse RQMTS" (who */
/*            depends on me, not just what am I waiting on) and an */
/*            on-demand job-flow diagram. */
/* */
/*            Read-only, like the run-history screen - there's */
/*            nothing to DO to a flow line, only look at it. */
/* */
/*            PRIMARY commands (typed on COMMAND ===>): */
/*              FLOW               - show every root's full tree */
/*              FLOW,JOB=jobname   - show only the connected chain */
/*                                   containing that job (every */
/*                                   ancestor root it traces back t */
/*                                   down through every descendant) */
/*                                   with that job marked >>> */
/* */
/*            A job with multiple predecessors (see lesson 2's */
/*            MERGE01 example) is rendered once under EACH parent - */
/*            for the small job counts this project ships with, tha */
/*            redundancy is more legible than a shared-node graph */
/*            layout would be worth building. Each occurrence shows */
/*            a "(REQUIRES ALL: ...)" annotation listing every */
/*            predecessor, so the multi-parent relationship is neve */
/*            ambiguous regardless of which branch you're reading i */
/*            from. */
/*********************************************************************/

  ADDRESS ISPEXEC
  "CONTROL ERRORS RETURN"
  TBL = 'OJSFTBL'

  /*-- read control table: job name, job-only predecessors (WAITFOR */
  /*-- dataset/time triggers (for root annotations), and everything */
  /*-- OJSCYC needs for classification */
  ADDRESS TSO "ALLOC F(FLCDD) DSN(OPENJES.CONTROL) SHR REUSE"
  ADDRESS TSO "EXECIO * DISKR FLCDD (STEM FC. FINIS"
  ADDRESS TSO "FREE F(FLCDD)"

  CN = 0
  DO FX = 1 TO FC.0
    FLINE_IN = STRIP(FC.FX)
    IF FLINE_IN = '' | LEFT(FLINE_IN,1) = '*' THEN ITERATE
    EQP = POS('=',FLINE_IN)
    IF EQP = 0 THEN ITERATE
    FKEY = TRANSLATE(STRIP(SUBSTR(FLINE_IN,1,EQP-1)))
    FVAL = STRIP(SUBSTR(FLINE_IN,EQP+1))
    IF FKEY = 'JOB' THEN DO
      CN = CN + 1
      CNAME.CN = TRANSLATE(FVAL)
      CPRED.CN = ''; CWAITDSV.CN = ''; CTIMEV.CN = ''; CCYCLEV.CN = ''
      CDAYSV.CN = ''; CDOMV.CN = ''; CMONTHSV.CN = ''; CDATESV.CN = ''
      CFREQV.CN = ''; CCTLST.CN = 'ACTIVE'
      CANYV.CN = ''; CDUEV.CN = ''
    END
    ELSE IF CN > 0 THEN DO
      IF FKEY = 'WAITFOR'   THEN CPRED.CN    = TRANSLATE(FVAL)
      IF FKEY = 'WAITFORDS' THEN CWAITDSV.CN = FVAL
      IF FKEY = 'WAITFORANY' THEN CANYV.CN   = TRANSLATE(FVAL)
      IF FKEY = 'DUEOUT'    THEN CDUEV.CN    = FVAL
      IF FKEY = 'TIME'      THEN CTIMEV.CN   = FVAL
      IF FKEY = 'CYCLE'     THEN CCYCLEV.CN  = TRANSLATE(FVAL)
      IF FKEY = 'DAYS'      THEN CDAYSV.CN   = TRANSLATE(FVAL)
      IF FKEY = 'DOM'       THEN CDOMV.CN    = TRANSLATE(FVAL)
      IF FKEY = 'MONTHS'    THEN CMONTHSV.CN = TRANSLATE(FVAL)
      IF FKEY = 'DATES'     THEN CDATESV.CN  = FVAL
      IF FKEY = 'FREQ'      THEN CFREQV.CN   = TRANSLATE(FVAL)
      IF FKEY = 'STATUS'    THEN CCTLST.CN   = TRANSLATE(FVAL)
    END
  END

  /*-- normalize legacy FREQ=/DAYS=-without-CYCLE=, same as elsewhe */
  DO CX = 1 TO CN
    IF CCYCLEV.CX = '' THEN DO
      IF CFREQV.CX = 'DAILY' THEN CCYCLEV.CX = 'DAILY'
      ELSE IF CFREQV.CX = 'MONTHEND' THEN DO
        CCYCLEV.CX = 'MONTHLY'
        CDOMV.CX   = 'LAST'
      END
      ELSE IF CDAYSV.CX <> '' THEN CCYCLEV.CX = 'WEEKLY'
    END
  END

  /*-- read state table: run status per job (default PENDING if thi */
  /*-- job has never been through an OJSCHED cycle yet) */
  ADDRESS TSO "ALLOC F(FLSDD) DSN(OPENJES.STATE) SHR REUSE"
  ADDRESS TSO "EXECIO * DISKR FLSDD (STEM FS. FINIS"
  ADDRESS TSO "FREE F(FLSDD)"

  SN = 0
  DO FX = 1 TO FS.0
    SLINE = STRIP(FS.FX)
    IF SLINE = '' THEN ITERATE
    SN = SN + 1
    PARSE VAR SLINE SNAME.SN SRUNST.SN .
  END

  NOWSTAMP = TIME('N')
  NOWHHMM  = SUBSTR(NOWSTAMP,1,2) || SUBSTR(NOWSTAMP,4,2)
  /* SSCN WINDOW, MINUTES - MUST MATCH OJSMONX SO   */
  LOOKAHEAD = 60
                      /* BOTH SCREENS AGREE ON WHAT COUNTS AS "SOON */

  /*-- classify every job into the same CA-7 queue codes the monito */
  /*-- screen uses, ANDing whichever of TIME/WAITFORDS/WAITFOR appl */
  /*-- ORing WAITFORANY= if present, with the same SCAN (scheduled- */
  /*-- scan lookahead) and LATE (due-out overdue) tiers OJSMONX has */
  DO CX = 1 TO CN
    RUNST = 'PENDING'
    DO SX = 1 TO SN
      IF SNAME.SX = CNAME.CX THEN DO
        RUNST = SRUNST.SX
        LEAVE
      END
    END

    IF CCTLST.CX = 'HELD' THEN QUEUE.CX = 'HLD'
    ELSE IF CCTLST.CX = 'CANCELLED' THEN QUEUE.CX = 'CNCL'
    ELSE IF RUNST = 'RUNNING' THEN QUEUE.CX = 'ACT'
    ELSE IF RUNST = 'COMPLETE' THEN QUEUE.CX = 'DONE'
    ELSE IF RUNST = 'FAILED' THEN QUEUE.CX = 'FAIL'
    ELSE DO
      TIMEOK = 1; TIMENOTYET = 0; MINSAWAY = -1
      DSOK = 1; JOBOK = 1

      IF CTIMEV.CX <> '' THEN DO
        IF OJSCYC(CCYCLEV.CX, CDAYSV.CX, CDOMV.CX, CMONTHSV.CX,,
                  CDATESV.CX) = 0 THEN TIMEOK = 0
        ELSE IF NOWHHMM < CTIMEV.CX THEN DO
          TIMEOK = 0
          TIMENOTYET = 1
          NOWMIN = SUBSTR(NOWHHMM,1,2)*60 + SUBSTR(NOWHHMM,3,2)
          TRGMIN = SUBSTR(CTIMEV.CX,1,2)*60 + SUBSTR(CTIMEV.CX,3,2)
          MINSAWAY = TRGMIN - NOWMIN
        END
      END

      IF CWAITDSV.CX <> '' THEN DO
        CDSLIST = TRANSLATE(CWAITDSV.CX,' ',',')
        DO DI = 1 TO WORDS(CDSLIST)
          IF SYSDSN(WORD(CDSLIST,DI)) <> 'OK' THEN DSOK = 0
        END
      END

      IF CPRED.CX <> '' THEN DO
        CWLIST = TRANSLATE(CPRED.CX,' ',',')
        DO WI = 1 TO WORDS(CWLIST)
          WNAME = WORD(CWLIST,WI)
          PREDST = 'PENDING'
          DO SX = 1 TO SN
            IF SNAME.SX = WNAME THEN DO
              PREDST = SRUNST.SX
              LEAVE
            END
          END
          IF PREDST <> 'COMPLETE' THEN JOBOK = 0
        END
      END

      ANYOK = 1
      IF CANYV.CX <> '' THEN DO
        ANYLIST = TRANSLATE(CANYV.CX,' ',',')
        ANYHIT = 0
        DO WI = 1 TO WORDS(ANYLIST)
          WNAME = WORD(ANYLIST,WI)
          PREDST = 'PENDING'
          DO SX = 1 TO SN
            IF SNAME.SX = WNAME THEN DO
              PREDST = SRUNST.SX
              LEAVE
            END
          END
          IF PREDST = 'COMPLETE' THEN ANYHIT = 1
        END
        ANYOK = ANYHIT
      END

      IF TIMEOK & DSOK & JOBOK & ANYOK THEN QUEUE.CX = 'RDY'
      ELSE IF DSOK & JOBOK & ANYOK & TIMENOTYET & MINSAWAY >= 0,
              & MINSAWAY <= LOOKAHEAD THEN QUEUE.CX = 'SCAN'
      ELSE QUEUE.CX = 'REQ'
    END

    IF CDUEV.CX <> '' THEN DO
      IF (QUEUE.CX = 'ACT' | QUEUE.CX = 'REQ' | QUEUE.CX = 'RDY',
         |QUEUE.CX='SCAN')&NOWHHMM>CDUEV.CX THEN QUEUE.CX='LATE'
    END
  END

  FILTMODE = ''
  FILTVAL  = ''
  FILTMSG  = 'EVERY ROOT (FULL FOREST)'

  ADDRESS ISPEXEC "LIBDEF ISPPLIB DATASET ID('OJS.PANELS') STACK"

  CALL BUILDTREE

  DO FOREVER
    ADDRESS ISPEXEC "TBTOP" TBL
    ADDRESS ISPEXEC "TBDISPL" TBL "PANEL(OJSFLOWP)"
    FXRC = RC
    CMD = TRANSLATE(STRIP(ZCMD))
    ZCMD = ''

    IF FXRC > 4 THEN LEAVE            /* PF3/END                     */

    IF CMD = 'FLOW' | LEFT(CMD,5) = 'FLOW,' |,
      LEFT(CMD,5) = 'FLOW ' THEN
      CALL HANDLEFLOW CMD
  END

  ADDRESS ISPEXEC "LIBDEF ISPPLIB"
  ADDRESS ISPEXEC "TBEND" TBL

EXIT 0

/*================================================================= */
/* HANDLEFLOW - PARSE AND APPLY A "FLOW" PRIMARY COMMAND */
/*================================================================= */
HANDLEFLOW:
  PARSE ARG FLCMD
  FLCMD2 = TRANSLATE(FLCMD, ' ', ',')
  PARSE VAR FLCMD2 . QUAL .
  QUAL = TRANSLATE(STRIP(QUAL))

  IF QUAL = '' THEN DO
    FILTMODE = ''; FILTVAL = ''; FILTMSG = 'EVERY ROOT (FULL FOREST)'
  END
  ELSE DO
    IF LEFT(QUAL,4) = 'JOB=' THEN FILTVAL = SUBSTR(QUAL,5)
    ELSE FILTVAL = QUAL
    FILTMODE = 'JOB'; FILTMSG = 'CHAIN CONTAINING JOB='FILTVAL
  END

  CALL BUILDTREE
RETURN

/*================================================================= */
/* BUILDTREE - (RE)CREATE OJSFTBL FROM THE PARSED CONTROL TABLE, */
/*             HONORING THE CURRENT FILTMODE/FILTVAL */
/*================================================================= */
BUILDTREE:
  "TBQUERY" TBL
  IF RC = 0 THEN ADDRESS ISPEXEC "TBEND" TBL
  ADDRESS ISPEXEC "TBCREATE" TBL "NAMES(FLINE) NOWRITE"

  FLINECNT = 0

  IF FILTMODE = 'JOB' THEN DO
    CALL FINDRELEVANTROOTS FILTVAL
    DO RX = 1 TO RELROOTCNT
      CALL RENDERNODE RELROOT.RX, 0
    END
    IF RELROOTCNT = 0 THEN DO
      FLINECNT = 1
      FLINE.1 = 'JOB "'FILTVAL'" NOT FOUND IN OPENJES.CONTROL.'
    END
  END
  ELSE DO CX = 1 TO CN
    IF CPRED.CX = '' & CANYV.CX = '' THEN CALL RENDERNODE CX, 0
  END

  DO FX = 1 TO FLINECNT
    FLINE = FLINE.FX
    ADDRESS ISPEXEC "TBADD" TBL
  END
RETURN

/*================================================================= */
/* RENDERNODE - RECURSIVELY RENDER ONE NODE AND ALL ITS SUCCESSORS, */
/*              INDENTED ONE LEVEL DEEPER EACH TIME. A JOB WITH */
/*              MULTIPLE PREDECESSORS IS RENDERED ONCE UNDER EACH O */
/*              (SEE MODULE HEADER) - A DEPTH CAP GUARDS AGAINST A */
/*              CONTROL-TABLE CYCLE (JOB A WAITING ON JOB B WAITING */
/*              JOB A) TURNING INTO INFINITE RECURSION. */
/*================================================================= */
RENDERNODE: PROCEDURE EXPOSE CNAME. CPRED. CWAITDSV. CTIMEV. CANYV.,
                              CDUEV. QUEUE. CN FLINE. FLINECNT FILTVAL,
                              FILTMODE
  ARG NODEIX, DEPTH

  IF DEPTH > 20 THEN DO
    FLINECNT = FLINECNT + 1
    FLINE.FLINECNT = COPIES('  ',DEPTH)'... (DEPTH LIMIT - POSSIBLE',
                     'CONTROL-TABLE CYCLE)'
    RETURN
  END

  INDENT = COPIES('  ', DEPTH)
  CONNECTOR = ''
  IF DEPTH > 0 THEN CONNECTOR = '+-> '

  MARK = ''
  IF FILTMODE = 'JOB' & CNAME.NODEIX = FILTVAL THEN MARK = '>>> '

  ANNOT = ''
  IF CPRED.NODEIX = '' & CANYV.NODEIX = '' THEN DO
    IF CTIMEV.NODEIX <> '' THEN ANNOT = ANNOT '(TIME='CTIMEV.NODEIX')'
  END
  IF CWAITDSV.NODEIX <> '' THEN
    ANNOT = ANNOT '(DATASET:' CWAITDSV.NODEIX')'
  IF CPRED.NODEIX = '' & CTIMEV.NODEIX = '' & CWAITDSV.NODEIX = '',
     & CANYV.NODEIX = '' THEN,
     ANNOT = '(TYPE=RUN - DEMAND/RERUN/FORCE ONLY)'
  IF WORDS(TRANSLATE(CPRED.NODEIX,' ',',')) > 1 THEN
    ANNOT = ANNOT '(REQUIRES ALL:' CPRED.NODEIX')'
  IF CANYV.NODEIX <> '' THEN
    ANNOT = ANNOT '(REQUIRES ANY:' CANYV.NODEIX')'
  IF CDUEV.NODEIX <> '' THEN
    ANNOT = ANNOT '(DUE:'CDUEV.NODEIX')'

  NAMEPART = INDENT || CONNECTOR || MARK || CNAME.NODEIX
  IF LENGTH(NAMEPART) < 34 THEN NAMEPART = LEFT(NAMEPART,34)
  LINE = NAMEPART '['||QUEUE.NODEIX||']'
  IF ANNOT <> '' THEN LINE = LINE STRIP(ANNOT)

  FLINECNT = FLINECNT + 1
  FLINE.FLINECNT = LINE

  DO CX = 1 TO CN
    ISCHILD = (WORDPOS(CNAME.NODEIX, TRANSLATE(CPRED.CX,' ',',')) > 0),
            | (WORDPOS(CNAME.NODEIX, TRANSLATE(CANYV.CX,' ',',')) > 0)
    IF ISCHILD THEN CALL RENDERNODE CX, DEPTH+1
  END
RETURN

/*================================================================= */
/* FINDRELEVANTROOTS - WALK BACKWARD FROM STARTNAME THROUGH WAITFOR */
/*                     PREDECESSORS UNTIL EVERY TRUE ROOT (NO JOB */
/*                     PREDECESSOR OF ITS OWN) IS FOUND - HANDLES A */
/*                     MULTI-PREDECESSOR JOB CORRECTLY, SINCE IT MA */
/*                     TRACE BACK TO MORE THAN ONE ROOT. */
/*================================================================= */
FINDRELEVANTROOTS: PROCEDURE EXPOSE CNAME. CPRED. CANYV. CN RELROOT.,
                                     RELROOTCNT
  ARG STARTNAME
  RELROOTCNT = 0

  FOUNDSTART = 0
  DO CX = 1 TO CN
    IF CNAME.CX = STARTNAME THEN FOUNDSTART = 1
  END
  IF FOUNDSTART = 0 THEN RETURN

  VISN = 1; VIS.1 = STARTNAME
  QH = 1; QT = 1; Q.1 = STARTNAME

  DO WHILE QH <= QT
    CUR = Q.QH
    QH = QH + 1

    CURIX = 0
    DO CX = 1 TO CN
      IF CNAME.CX = CUR THEN DO
        CURIX = CX
        LEAVE
      END
    END
    IF CURIX = 0 THEN ITERATE

    IF CPRED.CURIX = '' & CANYV.CURIX = '' THEN DO
      ALREADY = 0
      DO RX = 1 TO RELROOTCNT
        IF RELROOT.RX = CURIX THEN ALREADY = 1
      END
      IF ALREADY = 0 THEN DO
        RELROOTCNT = RELROOTCNT + 1
        RELROOT.RELROOTCNT = CURIX
      END
    END
    ELSE DO
      /*-- combine both WAITFOR= (AND) and WAITFORANY= (OR) lists - */
      /*-- either kind of link means CUR traces back through it */
      PLIST = TRANSLATE(CPRED.CURIX,' ',',') TRANSLATE(CANYV.CURIX,,
              ' ',',')
      DO PI = 1 TO WORDS(PLIST)
        PN = WORD(PLIST,PI)
        ALREADYVIS = 0
        DO VX = 1 TO VISN
          IF VIS.VX = PN THEN ALREADYVIS = 1
        END
        IF ALREADYVIS = 0 THEN DO
          VISN = VISN + 1
          VIS.VISN = PN
          QT = QT + 1
          Q.QT = PN
        END
      END
    END
  END
RETURN

