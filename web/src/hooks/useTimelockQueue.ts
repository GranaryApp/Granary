"use client";

import { useQuery } from "@tanstack/react-query";

export type QueueCall = { target: string; fn: string };
export type QueueOp = { id: string; calls: QueueCall[]; readyAt: string; ready: boolean };

type QueuePayload = { ops: QueueOp[]; scannedToBlock: string; error?: boolean };

/**
 * Pending GranaryTimelock operations, aggregated server-side (/api/timelock-queue)
 * from CallScheduled/CallExecuted/CallCancelled events. Read-only.
 */
export function useTimelockQueue() {
  const query = useQuery({
    queryKey: ["timelock-queue"],
    queryFn: async (): Promise<QueuePayload> => {
      const res = await fetch("/api/timelock-queue");
      if (!res.ok) throw new Error("queue fetch failed");
      return (await res.json()) as QueuePayload;
    },
    staleTime: 300_000,
  });
  return {
    ops: query.data?.ops,
    known: query.data !== undefined && !query.data.error,
    scannedToBlock: query.data?.scannedToBlock,
  };
}
