*********************************************************************
* MODULE   : OJSDIAG                                                 
* PROJECT  : OpenJES Scheduler (OJS) - V1.1 ASSEMBLER PREVIEW        
* FUNCTION : Read-only diagnostic probe. Built directly from real     
*            feedback: someone testing this preview on Hercules-      
*            hosted OS/390 V2R10 hit an S0C1 abend with no way to     
*            tell WHICH mechanism failed. This program isolates the   
*            two candidates - CVT/CSA access (via OJSFANCH, the same   
*            macro OJSRES/OJSJTE/OJSSTOP all use) and the CS           
*            (Compare and Swap) instruction the circular queue          
*            depends on - behind their own WTO messages, so the         
*            LAST message actually printed tells you exactly where       
*            things stopped, even without a dump.                         
*                                                                          
*            NEVER MODIFIES SHARED STORAGE. The CVT/CSA check only        
*            READS. The CS check operates on this program's OWN,          
*            local working storage (OJSDWORD below) - never CSA,          
*            never anything OJSRES/OJSJTE/OJSSTOP would ever touch.       
*                                                                          
*            Run this BEFORE assembling/activating anything else in      
*            this preview - see doc/v1-assembler-preview.md. If this     
*            program itself abends, that tells you precisely which       
*            underlying mechanism your system doesn't support, before    
*            you've risked anything running inside another job's         
*            address space.                                              
*                                                                         
*            Runs as an ordinary batch job in its own address space -    
*            same risk category as OJSSTOP, not OJSJTE's.                
*********************************************************************
OJSDIAG  CSECT
         OJSPROLG R12,OJSDSAVE
*
         WTO   'OJSDIAG - READ-ONLY DIAGNOSTIC, NEVER MODIFIES STORAGE'
         WTO   'OJSDIAG - TESTING CVT/CSA ACCESS VIA OJSFANCH'
*
         OJSFANCH R2,R3            R2 = ANCHOR ADDR, OR ZERO
         LTR   R2,R2
         BNZ   OJSD020
         WTO   'OJSDIAG - ANCHOR NOT FOUND (NORMAL IF OJSRES NEVER RAN)'
         B     OJSD030
OJSD020  DS    0H
         WTO   'OJSDIAG - ANCHOR FOUND - OJSRES MAY ALREADY BE ACTIVE'
OJSD030  DS    0H
         WTO   'OJSDIAG - CVT/CSA ACCESS SUCCEEDED, NO ABEND'
*
         WTO   'OJSDIAG - TESTING CS INSTRUCTION ON LOCAL STORAGE NEXT'
         WTO   'OJSDIAG - IF NO MORE MESSAGES FOLLOW, CS ABENDED HERE'
*
         L     R4,OJSDWORD         EXPECTED VALUE - MATCHES CURRENT
         LA    R5,99               REPLACEMENT VALUE - ARBITRARY,
*                                   NEVER READ BACK OR RELIED ON
         CS    R4,R5,OJSDWORD      LOCAL-STORAGE-ONLY CS - NEVER
*                                  TOUCHES CSA OR ANYTHING SHARED
*
         WTO   'OJSDIAG - CS INSTRUCTION SUCCEEDED - SUPPORTED HERE'
         WTO   'OJSDIAG - ALL CHECKS COMPLETE - NO ABEND'
*
         OJSEPILG 0
*
OJSDWORD DC    F'0'                LOCAL-ONLY CS TARGET - NEVER SHARED
OJSDSAVE DS    18F                 THIS MODULE'S OWN SAVE AREA
*
         COPY  OJSANCH
*
*-- REAL SYSTEM CVT DSECT - STANDARD, EXPECTED MACRO CALL, NEEDED BY *
*-- OJSFANCH FOR CVTPTR/CVTSHRVM (SEE OJSMAC's OWN HEADER COMMENT)   *
         CVT   DSECT=YES,LIST=NO
*
         LTORG
         END   OJSDIAG
