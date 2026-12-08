<script lang="ts">
// The bars grow once, on the first load of the app; coming back to this page later does not replay it.
let played = false
</script>

<script setup lang="ts">
import { computed } from 'vue'
import type { Num, Stage } from '@/api/types'
import NumLink from './NumLink.vue'
import { Tooltip, TooltipContent, TooltipTrigger } from '@/components/ui/tooltip'
import { copy } from '@/copy'
import { fmt } from '@/lib/format'

// The page's one bold element: a bar per stage (height = tickets in that status now) with what moved in under it,
// then the waiting pile and the on-hold pile. Stage colours follow the stage's place: the first is Not started, the
// last is Released, the one before it is Done, the ones between are being worked on.
const props = defineProps<{ stages: Stage[]; waiting: Num; waitingStale: Num; hold: Num; days: 7 | 30 }>()

const grow = !played
played = true


const top = computed(() => Math.max(1, ...props.stages.map((s) => s.now.n)))
const items = computed(() =>
  props.stages.map((stage, i) => {
    const last = i === props.stages.length - 1
    const kind = i === 0 ? 'new' : last ? 'released' : i === props.stages.length - 2 ? 'done' : 'working'
    const idle = kind === 'working' && stage.now.n === 0 && (stage.moved_in?.n ?? 0) === 0
    return {
      stage,
      kind,
      idle,                                                       // nothing in it and nothing moved in: not used yet
      share: stage.now.n > 0 ? (stage.now.n / top.value) * 100 : 0,       // % of the well
      color: { new: 'var(--new)', working: 'var(--working)', done: 'var(--done)', released: 'var(--closed)' }[kind],
      delay: `${i * 45}ms`,
    }
  }),
)
</script>

<template>
  <section data-testid="pipeline" aria-labelledby="pipeline-title" class="mt-7 rounded-[22px] bg-wash px-4 pt-6 pb-5 sm:px-7 sm:pt-7">
    <div class="flex flex-wrap items-baseline justify-between gap-x-4 gap-y-1">
      <h2 id="pipeline-title" class="text-[17px] font-semibold tracking-[-0.005em]">{{ copy.overview.pipeline.title }}</h2>
      <p class="m-0 text-[13px] text-ink-2">{{ copy.overview.pipeline.help(days) }}</p>
    </div>

    <ol class="lane m-0 mt-[18px] grid list-none grid-cols-2 gap-y-[22px] p-0 min-[641px]:grid-cols-4 min-[1001px]:grid-cols-7" :class="{ grow }">
      <li v-for="(item, i) in items" :key="item.stage.label" class="stage relative block min-w-0 pr-[18px]" :data-stage="item.stage.label">
        <Tooltip>
          <TooltipTrigger as-child>
            <a
              data-testid="stage-now"
              :href="item.stage.now.url ?? undefined"
              target="_blank"
              rel="noopener"
              class="block rounded-[10px] text-inherit no-underline"
            >
              <span class="flex h-5 items-center gap-1.5 text-[13px] font-medium text-ink-2">
                {{ item.stage.label }}
                <span v-if="item.idle" class="rounded-full bg-track px-[7px] py-px text-[11px] font-semibold text-blue-deep">{{ copy.overview.pipeline.newTag }}</span>
              </span>
              <span class="well relative mt-2 flex h-[96px] items-end min-[641px]:h-[150px] border-b border-line-2" aria-hidden="true">
                <span
                  data-testid="stage-bar"
                  class="bar block w-[46px] rounded-t-[4px]"
                  :class="{ zero: item.share === 0, flow: item.kind === 'released' }"
                  :style="{ height: item.share ? `max(3px, ${item.share}%)` : '24px', backgroundColor: item.share ? item.color : 'transparent', animationDelay: item.delay }"
                />
              </span>
              <span data-testid="stage-count" class="count num mt-3 block text-[38px] leading-none">{{ fmt(item.stage.now.n) }}</span>
            </a>
          </TooltipTrigger>
          <TooltipContent side="top">
            <b>{{ fmt(item.stage.now.n) }}</b>
            {{ item.kind === 'released' ? copy.overview.pipeline.released(days) : copy.overview.pipeline.stageNow(item.stage.label) }}{{ item.kind === 'done' ? copy.overview.pipeline.done : '' }}
          </TooltipContent>
        </Tooltip>

        <div data-testid="stage-moved" class="mt-1.5 min-h-[18px] text-[12.5px] text-ink-2">
          <template v-if="item.kind === 'released'">{{ copy.overview.pipeline.released(days) }}</template>
          <template v-else-if="i === 0">{{ copy.overview.pipeline.waitingToStart }}</template>
          <template v-else-if="item.idle">{{ copy.overview.pipeline.notUsed }}</template>
          <template v-else-if="item.stage.moved_in">
            <b class="font-semibold text-ink"><NumLink :num="item.stage.moved_in">+{{ fmt(item.stage.moved_in.n) }}</NumLink></b> {{ copy.overview.pipeline.moved }}<template v-if="item.stage.reopened">, {{ copy.overview.pipeline.reopened(item.stage.reopened) }}</template>
          </template>
        </div>
      </li>
    </ol>

    <div data-testid="pipeline-side" class="mt-[22px] flex flex-wrap gap-x-9 gap-y-3 border-t border-line-2 pt-4">
      <p class="m-0">
        <span class="mr-1.5 inline-block size-2.5 -translate-y-0.5 rounded-full bg-waiting" aria-hidden="true" />
        <NumLink :num="waiting" class="num mr-2 text-[26px]" /> <span class="text-ink-2">{{ copy.overview.pipeline.waiting }} <NumLink :num="waitingStale" /> {{ copy.overview.pipeline.stale }}</span>
      </p>
      <p class="m-0">
        <span class="mr-1.5 inline-block size-2.5 -translate-y-0.5 rounded-full bg-new" aria-hidden="true" />
        <NumLink :num="hold" class="num mr-2 text-[26px]" /> <span class="text-ink-2">{{ copy.overview.pipeline.hold }}</span>
      </p>
    </div>
  </section>
</template>

<style scoped>
/* the arrow between stages, wherever a stage is followed by another one in its row */
.stage:not(:last-child) .well::after {
  content: '';
  position: absolute;
  right: -2px;
  bottom: -5px;
  width: 9px;
  height: 9px;
  border-top: 1.5px solid var(--ink-3);
  border-right: 1.5px solid var(--ink-3);
  transform: rotate(45deg);
  background: var(--wash);
}
@media (min-width: 641px) and (max-width: 1000px) {
  .stage:nth-child(4n) .well::after {
    display: none;
  }
}
@media (max-width: 640px) {
  .stage .well::after {
    display: none;
  }
}
.bar {
  transform-origin: bottom;
}
.bar.zero {
  border: 1.5px dashed var(--line-2);
  border-bottom: 0;
}
.bar.flow {
  background-image: repeating-linear-gradient(135deg, rgb(255 255 255 / 0.55) 0 3px, transparent 3px 7px);
}
.grow .bar {
  animation: grow 700ms cubic-bezier(0.2, 0.7, 0.2, 1) both;
}
.stage a:hover .count {
  color: var(--blue-deep);
}
</style>
